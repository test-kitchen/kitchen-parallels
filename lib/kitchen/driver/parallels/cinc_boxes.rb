# Copyright 2026 Dan Webb
# SPDX-License-Identifier: Apache-2.0

require "digest" unless defined?(Digest)
require "net/http" unless defined?(Net::HTTP)
require "openssl" unless defined?(OpenSSL)
require "uri" unless defined?(URI)

require_relative "upload_body"

module Kitchen
  module Driver
    class CincBoxes
      BOX_NAME = %r{\A[a-z0-9][a-z0-9._-]{0,79}/[a-z0-9][a-z0-9._-]{0,79}\z}
      VERSION = /\A\d{1,9}\.\d{1,9}\.\d{1,9}\z/

      def initialize(url:, box:, version:, token:)
        if url.nil? || url.to_s.strip.empty?
          raise ActionFailed, "Please set the publish URL for Cinc Boxes. Vagrant Cloud is no longer supported as a publishing option."
        end

        @origin = secure_url(url)
        unless ["", "/"].include?(@origin.path) && @origin.query.nil?
          raise ActionFailed, "Set the Cinc Boxes publish URL to the HTTPS registry origin"
        end

        unless BOX_NAME.match?(box.to_s) && VERSION.match?(version.to_s)
          raise ActionFailed, "Set driver.publish_box to a namespace/box name and driver.publish_version to an exact numeric version"
        end
        unless token.is_a?(String) && token.match?(/\A[!-~]{1,512}\z/)
          raise ActionFailed, "Set KITCHEN_CINC_BOXES_TOKEN to a Cinc Boxes publishing token for the target namespace"
        end

        @box = box.to_s
        @version = version.to_s
        @token = token
        @box_path = "/api/v2/box/#{box}"
        @version_path = "#{@box_path}/version/#{version}"
      end

      def coordinates
        [@origin.origin, @box, @version, "parallels", "arm64"]
      end

      def release_key
        Digest::SHA256.hexdigest([@origin.origin, @box, @version].join("\0"))
      end

      def prepare(resume:)
        namespace, name = @box.split("/")
        request_json(Net::HTTP::Post, "/api/v2/boxes", "prepare the box", body: { box: { username: namespace, name: name } })
        release = request_json(Net::HTTP::Post, "#{@box_path}/versions", "prepare the release", body: { version: { version: @version } })
        status = release["status"]
        if release["version"] == @version && (status == "unreleased" || (resume && status == "active"))
          return status
        end

        raise ActionFailed, "Cinc Boxes release #{@box} #{@version} must be a draft. Choose a new version for a published release."
      end

      def publish(archive, active:, checksum:, &progress)
        return verify_release(checksum, File.size(archive)) if active

        provider = "#{@version_path}/provider/parallels/arm64"
        request_json(Net::HTTP::Put, provider, "declare the Parallels variant",
          body: { provider: { architecture: "arm64", checksum_type: "sha256", checksum: checksum } })
        link = request_json(Net::HTTP::Get, "#{provider}/upload", "request an upload URL")
        upload = secure_url(link["upload_path"])
        unless same_origin?(upload) && upload.path.match?(%r{\A/api/v2/upload/[a-f0-9]{64}\z}) && upload.query.nil?
          raise ActionFailed, "Cinc Boxes returned an upload URL outside the configured registry"
        end

        File.open(archive, "rb") do |file|
          put = Net::HTTP::Put.new(upload.request_uri, "Content-Type" => "application/octet-stream")
          put.content_length = file.size
          put.body_stream = UploadBody.new(file, &progress)
          progress.call("Uploading the Parallels box to #{@origin.origin} (#{UploadBody.size_label(file.size)})")
          request(upload, put, "upload the Parallels archive")
        end

        progress.call("Upload accepted. Publishing Cinc Boxes release #{@box} #{@version}")
        request_json(Net::HTTP::Put, "#{@version_path}/release", "publish the release")
        verify_release(checksum, File.size(archive))
      end

      def verify_release(checksum, bytes)
        if defined?(Box::Registry)
          return verify_consumer(checksum, bytes)
        end

        # Older Core versions only expose the Vagrant metadata endpoint.
        path = "/api/v2/vagrant/#{@box}"
        metadata = request_json(Net::HTTP::Get, path, "read the published release", authenticate: false)
        release = Array(metadata["versions"]).find do |entry|
          entry.is_a?(Hash) && entry["version"] == @version && entry["status"] == "active"
        end
        variant = Array(release&.fetch("providers", nil)).find do |entry|
          entry.is_a?(Hash) && entry.values_at("name", "architecture", "checksum_type", "checksum") == ["parallels", "arm64", "sha256", checksum]
        end
        raise ActionFailed, "Cinc Boxes did not expose the published Parallels variant and SHA-256" unless variant

        check_download(variant["url"], path, bytes, checksum)
      rescue UserError => e
        raise ActionFailed, "Cannot resolve published Parallels box: #{e.message}"
      end

      private

      def verify_consumer(checksum, bytes)
        catalog = Box::Registry.new(@origin.origin).catalog(@box)
        entry = catalog.find(name: @box, version: @version, provider: "parallels", architecture: "arm64")
        unless entry["sha256"] == checksum && (!entry["bytes"] || entry["bytes"] == bytes)
          raise ActionFailed, "Published Parallels archive differs from the verified export"
        end
        unless same_origin?(secure_url(entry.fetch("url")))
          raise ActionFailed, "Cinc Boxes returned an archive URL outside the configured registry"
        end

        Dir.mktmpdir("kitchen-release-") do |directory|
          catalog.stage_verified_archive(entry.merge("bytes" => bytes), File.join(directory, "release.box"),
            mismatch: "Downloaded Parallels box differs from the verified export")
        end
        URI.join(@origin, "/api/v1/box/#{@box}").to_s
      end

      def check_download(url, path, bytes, checksum)
        download = secure_url(url)
        unless same_origin?(download)
          raise ActionFailed, "Cinc Boxes returned an archive URL outside the configured registry"
        end

        digest = Digest::SHA256.new
        remaining = bytes
        get = Net::HTTP::Get.new(download.request_uri, "Accept-Encoding" => "identity")
        request(download, get, "download the published archive") do |response|
          raise ActionFailed, "Unexpected published archive response" unless response.code == "200"

          response.read_body do |chunk|
            remaining -= chunk.bytesize
            raise ActionFailed, "Oversized Parallels archive" if remaining < 0

            digest.update(chunk)
          end
        end
        unless remaining == 0 && digest.hexdigest == checksum
          raise ActionFailed, "Downloaded Parallels box differs from the verified export"
        end

        URI.join(@origin, path).to_s
      end

      def request_json(method, path, description, body: nil, authenticate: true)
        url = URI.join(@origin, path)
        message = method.new(url.request_uri, "Accept" => "application/json")
        message["Authorization"] = "Bearer #{@token}" if authenticate
        if body
          message["Content-Type"] = "application/json"
          message.body = JSON.generate(body)
        end
        value = JSON.parse(request(url, message, description).body.to_s)
        return value if value.is_a?(Hash)

        raise ActionFailed, "Cinc Boxes returned invalid JSON while attempting to #{description}"
      rescue JSON::ParserError
        raise ActionFailed, "Cinc Boxes returned invalid JSON while attempting to #{description}"
      end

      def request(url, message, description, &block)
        http = Net::HTTP.new(url.host, url.port)
        http.use_ssl = true
        http.verify_mode = OpenSSL::SSL::VERIFY_PEER
        http.open_timeout = 15
        http.read_timeout = 120
        http.write_timeout = 120
        http.max_retries = 0
        response = http.request(message, &block)
        return response if response.is_a?(Net::HTTPSuccess)

        raise ActionFailed, "Cinc Boxes could not #{description} (HTTP #{response.code})"
      rescue OpenSSL::SSL::SSLError
        raise ActionFailed, "Cinc Boxes TLS verification failed while attempting to #{description}"
      rescue IOError, SystemCallError, SocketError, Timeout::Error, Net::HTTPBadResponse
        raise ActionFailed, "Cinc Boxes connection failed while attempting to #{description}"
      end

      def same_origin?(url)
        url.hostname.casecmp?(@origin.hostname) && url.port == @origin.port
      end

      def secure_url(value)
        url = URI.parse(value.to_s)
        return url if url.is_a?(URI::HTTPS) && url.host && url.userinfo.nil? && url.fragment.nil?

        raise ActionFailed, "Cinc Boxes requires an HTTPS URL without embedded credentials or fragments"
      rescue URI::InvalidURIError
        raise ActionFailed, "Cinc Boxes requires a valid HTTPS URL"
      end
    end
  end
end

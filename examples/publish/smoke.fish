#!/usr/bin/env fish

set -l instance publish-ubuntu-arm64
kitchen verify "$instance"
or exit $status
if test "$argv[1]" = publish
    kitchen publish "$instance"
end

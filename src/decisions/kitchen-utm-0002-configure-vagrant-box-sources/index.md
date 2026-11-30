---
title: "Configure Vagrant box sources"
layout: default
---
# Configure Vagrant box sources

Status: Accepted

The default box format is a Vagrant `.box` archive for provider `utm`. A named box can be resolved from a Vagrant-compatible registry, with an additional URL supplied by the operator as a fallback. Tests must cover a successful primary lookup and fallback for the same box version, provider and architecture. The local archive path is also a supported box source.

An operator-specific registry belongs in local configuration. Public code, documentation and continuous integration use generic configuration examples and test fixtures.


[Decision source on GitHub](https://github.com/test-kitchen/kitchen-utm/blob/cba90e604b51db5b9dca81f5a8619d8c42fc16d6/docs/adr/0002-configure-vagrant-box-sources.md)

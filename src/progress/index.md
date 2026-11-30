---
title: Progress
layout: default
---
# Progress

Snapshot from 30 November 2026. The linked issues and pull requests carry the latest status.

## UTM

UTM is the first reference driver. Live Linux runs verify distinct SSH guests, guest isolation and cleanup. The remaining checks feed the shared test criteria for each driver.

[UTM development and pull requests](https://github.com/test-kitchen/kitchen-utm/pulls)

## Parallels

Two different instances created concurrently from one image, reached separate SSH guests and cleaned up on Kitchen 4.2.1. The linked-clone draft verified guest and disk isolation with pinned core, including protection of the source snapshot while the clones ran. Same-instance coordination and live host-only isolation remain open.

[Linked-clone draft](https://github.com/test-kitchen/kitchen-parallels/pull/23)

[Reusable-box identity test (IMG-07)](../gap-analysis/parallels/#img-07-reusable-box-identity)

## VirtualBox

The driver rollout tracker records the evidence and remaining checks for all capability IDs, including network isolation and parallel creation.

[VirtualBox rollout tracker](https://github.com/test-kitchen/kitchen-virtualbox/issues/36)

## Test Kitchen core

The managed VM lifecycle proposal gives drivers a common way to coordinate instance state and decide when a failed action can be retried. The proposal is tracked independently of the driver releases.

[Managed VM lifecycle proposal](https://github.com/test-kitchen/test-kitchen/pull/2157)

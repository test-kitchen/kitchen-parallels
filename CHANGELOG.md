# Changelog

## [0.2.0](https://github.com/test-kitchen/kitchen-parallels/compare/v0.1.0...v0.2.0) (2026-12-10)


### Features

* configure Parallels CPU and memory ([#20](https://github.com/test-kitchen/kitchen-parallels/issues/20)) ([53e3830](https://github.com/test-kitchen/kitchen-parallels/commit/53e383016747f812a3926aad9564d9afc765de44))
* configure Parallels VM networking ([#25](https://github.com/test-kitchen/kitchen-parallels/issues/25)) ([e935537](https://github.com/test-kitchen/kitchen-parallels/commit/e9355372151db831912381baf2f8cf6768e41bae))
* create linked Parallels clones ([#23](https://github.com/test-kitchen/kitchen-parallels/issues/23)) ([4ede53e](https://github.com/test-kitchen/kitchen-parallels/commit/4ede53e8e9296f2980fe8753725f5f84033cc734))
* forward UDP ports through Parallels NAT ([#45](https://github.com/test-kitchen/kitchen-parallels/issues/45)) ([82077eb](https://github.com/test-kitchen/kitchen-parallels/commit/82077eb47d3314da14dd9da3bb734bea36a7585b))
* package stopped Parallels instances ([#22](https://github.com/test-kitchen/kitchen-parallels/issues/22)) ([141d4ad](https://github.com/test-kitchen/kitchen-parallels/commit/141d4adf61a75803fc6e78b072fac1cec281f3c2))
* report Parallels VM status and diagnostics ([#19](https://github.com/test-kitchen/kitchen-parallels/issues/19)) ([85e8650](https://github.com/test-kitchen/kitchen-parallels/commit/85e8650b4bac0c048deaa86c09b8d1da0cf936ad))
* restore Parallels VM snapshots ([#24](https://github.com/test-kitchen/kitchen-parallels/issues/24)) ([1780011](https://github.com/test-kitchen/kitchen-parallels/commit/1780011338c6e4864b2746de504fd5ad66b0afec))
* select a Parallels bridge interface ([#44](https://github.com/test-kitchen/kitchen-parallels/issues/44)) ([fb1c95b](https://github.com/test-kitchen/kitchen-parallels/commit/fb1c95b8b3236ed2a3bb4be0af28bae7e139659a))
* select fallback Parallels forwarding ports ([#47](https://github.com/test-kitchen/kitchen-parallels/issues/47)) ([85fb5c8](https://github.com/test-kitchen/kitchen-parallels/commit/85fb5c8f9595f39b2fa2a550adc16096ea60577f))
* select named Parallels host-only networks ([#48](https://github.com/test-kitchen/kitchen-parallels/issues/48)) ([8867197](https://github.com/test-kitchen/kitchen-parallels/commit/88671970c49069c7d16bafa466b27f4fd0bc6a4b))
* support WinRM on Parallels guests ([37c5096](https://github.com/test-kitchen/kitchen-parallels/commit/37c5096d136dc8e606692e78ed5e140cf4d8b1db))
* use shared box URLs in Parallels ([#32](https://github.com/test-kitchen/kitchen-parallels/issues/32)) ([24d3235](https://github.com/test-kitchen/kitchen-parallels/commit/24d3235a9f40f2edf5e7baacc557af498373219b))
* use shared Parallels box publication ([#36](https://github.com/test-kitchen/kitchen-parallels/issues/36)) ([df05bd4](https://github.com/test-kitchen/kitchen-parallels/commit/df05bd49fef35685c5304e97657d3b21ec417024))


### Bug Fixes

* allow Test Kitchen 5 ([#51](https://github.com/test-kitchen/kitchen-parallels/issues/51)) ([4afc162](https://github.com/test-kitchen/kitchen-parallels/commit/4afc162bebf35c77488694667e29e60d3830ee58))
* preserve the Minitest fallback in Renovate ([#39](https://github.com/test-kitchen/kitchen-parallels/issues/39)) ([40245f5](https://github.com/test-kitchen/kitchen-parallels/commit/40245f5ebaae66d5ff7f55840435c2e85b174c44))
* prime Parallels static IPv4 connectivity ([#50](https://github.com/test-kitchen/kitchen-parallels/issues/50)) ([e2c31f1](https://github.com/test-kitchen/kitchen-parallels/commit/e2c31f1eb062f6e2a44bd2aa972f4426935a387d))
* refresh NIC MACs on first cold boot of imports ([#33](https://github.com/test-kitchen/kitchen-parallels/issues/33)) ([1e1c6c8](https://github.com/test-kitchen/kitchen-parallels/commit/1e1c6c8614f1e4d54e7ede055cffdeca94274b1c))
* reject occupied TCP forward ports ([#41](https://github.com/test-kitchen/kitchen-parallels/issues/41)) ([b115c9d](https://github.com/test-kitchen/kitchen-parallels/commit/b115c9dad1259a6072fbf60279e0ceccd24f7125))
* retry transient static IPv4 result errors ([#49](https://github.com/test-kitchen/kitchen-parallels/issues/49)) ([34e259b](https://github.com/test-kitchen/kitchen-parallels/commit/34e259bf3638cd5d97ac91c391c5fddd77770964))
* retry transient static IPv4 setup errors ([#42](https://github.com/test-kitchen/kitchen-parallels/issues/42)) ([82a2a04](https://github.com/test-kitchen/kitchen-parallels/commit/82a2a04e99fd06b0873736b4ab27f6ac47814402))
* retry transient static IPv4 wait errors ([#46](https://github.com/test-kitchen/kitchen-parallels/issues/46)) ([b638805](https://github.com/test-kitchen/kitchen-parallels/commit/b63880578a926cb9b8117a880b22ecd6bf5e6516))
* use guest-confirmed static IPv4 on Parallels ([#34](https://github.com/test-kitchen/kitchen-parallels/issues/34)) ([129ebf0](https://github.com/test-kitchen/kitchen-parallels/commit/129ebf04e910759f13df8d27aca18ff63e95a948))
* validate local Parallels box architecture ([#35](https://github.com/test-kitchen/kitchen-parallels/issues/35)) ([c55de33](https://github.com/test-kitchen/kitchen-parallels/commit/c55de33129442d1efb491501831b49dc2c1a3fef))

## 0.1.0 (2026-11-26)


### Features

* add Apache smoke suites and gem publishing ([#2](https://github.com/test-kitchen/kitchen-parallels/issues/2)) ([c9c92e6](https://github.com/test-kitchen/kitchen-parallels/commit/c9c92e68754d7e6150d95e77916d0c355e631623))
* add Parallels driver for Test Kitchen ([bf46100](https://github.com/test-kitchen/kitchen-parallels/commit/bf4610077bd57eee815ee1b570fe148d5c3f7f1d))


### Bug Fixes

* require Test Kitchen 4.2 ([#5](https://github.com/test-kitchen/kitchen-parallels/issues/5)) ([1773fd3](https://github.com/test-kitchen/kitchen-parallels/commit/1773fd3e8fafbda942910ce3b611658297f8ffe9))

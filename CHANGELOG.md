# Changelog

Version history of notable project changes, using [conventional commits](https://www.conventionalcommits.org/):

- - -
## v0.5.1 - 2026-12-26
#### Bug Fixes
- (**last-installed**) use package architecture in CachyOS links - (ba0a695) - dcog989

- - -

## v0.5.0 - 2026-12-26
#### Features
- (**dicmerge**) add just install recipe and document the just-only workflow - (303c976) - dcog989
- (**dicmerge**) rename markdownrs source to joto - (37f086f) - dcog989
- (**scripts**) add sysdr plugin front end with whitelist and tests - (29a6fba) - dcog989
#### Bug Fixes
- (**dicmerge**) stop prompting to write when the newest snapshot is unchanged - (f29c306) - dcog989
- (**lact-gaming**) correct app keys, record mode IDs, propagate modeset failures - (daa908b) - dcog989
- (**scripts**) format existing shell files and quote hyphenated array keys - (9970c9d) - dcog989
- (**scripts**) move format-check-py out of the synced format.just - (4d00061) - dcog989
#### Miscellaneous Chores
- (**deps**) bump taiki-e/install-action from 2.91.2 to 2.91.7 - (d5e884e) - dependabot[bot]
- (**deps**) bump taiki-e/install-action from 2.90.17 to 2.91.2 - (057ef0e) - dependabot[bot]
- (**deps**) bump taiki-e/install-action from 2.90.12 to 2.90.17 - (5b29a72) - dependabot[bot]
- (**deps**) bump astral-sh/setup-uv from 10.4.1 to 10.4.2 - (737c7ff) - dependabot[bot]
- updates - (b57f0e8) - dcog989
- updates - (2f8ec60) - dcog989
- exclude .copier-answers.yml from yamlfmt - (843761d) - dcog989

- - -

## v0.4.4 - 2026-12-05
#### Bug Fixes
- (**scripts**) narrow dicmerge CI format check to ruff - (85c0b7e) - dcog989

- - -

## v0.4.3 - 2026-12-05
#### Bug Fixes
- (**dicmerge**) keep the debug log under ~/dicmerge - (ace6f14) - dcog989
- (**repository-clean**) match taplo excludes in nested directories - (7423cf5) - dcog989
#### Continuous Integration
- (**release**) extract notes from CHANGELOG and verify the tag version - (8456b59) - dcog989
#### Miscellaneous Chores
- (**deps**) set dependabot commit prefix - (fd4d939) - dcog989
- (**deps**) bump astral-sh/setup-uv from 10.4.0 to 10.4.1 - (b345790) - dependabot[bot]
- (**deps**) bump taiki-e/install-action from 2.90.11 to 2.90.12 - (cbca653) - dependabot[bot]
- sync formatter setup from scaffold - (73355a1) - dcog989
- sync .gitignore from scaffold - (8319efe) - dcog989

- - -

## v0.4.2 - 2026-12-02
#### Bug Fixes
- (**big-files**) keep a name containing a newline in one record - (f03505c) - dcog989
- (**dicmerge**) keep Chromium checksums and skip running apps - (1e2e2f2) - dcog989
- (**dicmerge**) harden config and dictionary write-back - (7dfdd8a) - dcog989
- (**git-maintenance**) colour the reclaimed total by sign - (e7553a6) - dcog989
- (**health-check**) report a disk whose SMART health cannot be read - (78636ba) - dcog989
- (**lact-gaming**) restore fractional refresh rates exactly - (9348b34) - dcog989
- (**long-files**) keep a name containing a newline in one record - (4b40dc4) - dcog989
- (**old-files**) report a fully dormant tree once - (abf883e) - dcog989
- (**opencode-maintenance**) keep sessions under a missing root, sweep automations - (074771f) - dcog989
- skip write prompt when output and sources are current - (52589cf) - dcog989
#### Tests
- (**opencode-maintenance**) cover the dead-path and sweep deletes - (ce69fa9) - dcog989
#### Refactoring
- (**repository-clean**) drop the redundant AUR dependency sweep - (6f7f0dd) - dcog989
#### Miscellaneous Chores
- (**cog**) add the cog.toml header - (e96bf5c) - dcog989
- (**cog**) adopt the minimal cog.toml format - (f0b7a43) - dcog989

- - -

## v0.4.1 - 2026-12-02
#### Bug Fixes
- (**lact-gaming**) register restarted apps in an app scope - (870adba) - dcog989
#### Documentation
- (**readme**) document just recipes and lact-gaming app scopes - (5646b26) - dcog989
- agents.md refined - (cc8bd04) - dcog989
#### CI
- disable setup-go module cache - (6790752) - dcog989
- remove uv from dependabot - (e4224f0) - dcog989
#### Chores
- (**deps**) bump actions/setup-go from 7.0.0 to 7.1.0 - (38ced33) - dependabot[bot]
- updates - (3df6f55) - dcog989

- - -

## v0.4.0 - 2026-11-28
#### CI
- (**scripts**) sync scaffold workflows and enable shellcheck - (aa14d87) - dcog989
- pin remaining workflow actions and restore pre-bump checks - (45ce713) - dcog989
#### Chores
- (**scripts**) restore the full justfile and make its checks pass - (66bb165) - dcog989
- updates - (5966675) - dcog989

- - -

## v0.3.1 - 2026-11-28
#### Chores
- (**cog**) allow dependabot dev scope and sync package version on bump - (e37f9ff) - dcog989
- (**deps**) bump astral-sh/setup-uv from 10.3.3 to 10.4.0 - (37e71f8) - dependabot[bot]
- (**deps-dev**) bump types-pyyaml in /src/dicmerge in the tooling group - (0bf4792) - dependabot[bot]

- - -

## v0.3.0 - 2026-11-21
#### Features
- (**dicmerge**) add a build recipe - (fd5c31c) - dcog989
#### Bug Fixes
- (**dicmerge**) require the uv lockfile in check - (df5b23c) - dcog989
#### CI
- install just in the release job - (fd07c10) - dcog989
#### Chores
- (**scripts**) call just from the git hooks - (2b3495c) - dcog989
- (**scripts**) close the remaining raw-command gaps - (f49f963) - dcog989
- (**scripts**) call the just recipes from the docs - (413ba4a) - dcog989
- (**scripts**) wrap the remaining dev scripts in just - (9317a93) - dcog989
- (**scripts**) add an update recipe - (00efc5c) - dcog989
- (**scripts**) add a justfile for the dicmerge commands - (878ed75) - dcog989
- updates - (eb608a2) - dcog989

- - -

## v0.2.0 - 2026-11-15
#### Features
- (**git-maintenance**) color-code per-repo output - (aa49031) - dcog989
#### Bug Fixes
- (**git-maintenance**) let gc reclaim commits discarded by reset/amend/rebase - (175a4e3) - dcog989
- (**opencode-maintenance**) match bare opencode processes, drop legacy message/part rows, sweep uncascaded orphans, count - (0566946) - dcog989
- (**repository-clean**) report failure when AUR dep removal exits non-zero - (f196720) - dcog989

- - -

## v0.1.2 - 2026-11-14
#### Bug Fixes
- (**cog**) allow the cog scope in the commit allowlist - (a5a88f2) - dcog989

- - -

## v0.1.1 - 2026-11-14
#### Bug Fixes
- (**cog**) push the bump commit and release tag after cog bump - (ee7e817) - dcog989

- - -

## v0.1.0 - 2026-11-14
#### Features
- (**dicmerge**) timestamped output under ~/dicmerge - (128b0cb) - dcog989
- (**dicmerge**) save a timestamped run report - (f83c050) - dcog989
- (**dicmerge**) report new words per source on write-back - (aa74093) - dcog989
- (**dicmerge**) preview and confirm before writing output and sources - (144c2f3) - dcog989
- (**dicmerge**) add Codebook TOML source - (fbcafb1) - dcog989
- (**flac-conversion**) report source against output bytes after convert and verify - (3289af7) - dcog989
- (**flac-conversion**) require bit-identical PCM for tag-only rewrites in verify - (237916c) - dcog989
- (**flac-conversion**) warn in verify when a converted output reaches full scale - (3179eef) - dcog989
- (**flac-conversion**) rewrite files with a stray ID3v2 tag, copying tags with metaflac - (236007e) - dcog989
- (**flac-conversion**) add 16-bit/48 kHz FLAC cap script with scan, convert and verify modes - (5a7de41) - dcog989
- (**git-maintenance**) make untracking tracked+ignored files opt-in with -u - (daef483) - dcog989
- (**git-maintenance**) name affected repos in summary report - (da36003) - dcog989
- (**install-apps**) fail fast when yay is missing - (1e0bf1e) - dcog989
- (**lact-gaming**) park the Cachy-Update systray applet - (0290fa6) - dcog989
- (**last-installed**) hyperlink package names to packages.cachyos.org - (f5c3ee8) - dcog989
- (**last-installed**) mark AUR packages with a pink *AUR tag - (c4b4348) - dcog989
- (**music**) normalize date tags to a four-digit year - (b2e2f41) - dcog989
- (**opencode-maintenance**) ask for settings interactively and back up the DB first - (d909263) - dcog989
- (**opencode-maintenance**) add interactive age-based session pruning - (30d58bf) - dcog989
- (**scripts**) split file reporters into long-files and size-based big-files - (6a1eb7a) - dcog989
- (**scripts**) merge git-ignore-tidy into git-maintenance - (775bc95) - dcog989
- (**scripts**) add lact-gaming hook to switch refresh rate and park tray apps - (1cc3ce6) - dcog989
- (**stale**) show days-old column, color coded - (9f2a6ec) - dcog989
- add markdownrs + opencode, refine docs - (6d672d4) - dcog989
- add cleanup summary to repository-clean - (681df05) - dcog989
- accept an optional line limit in big-files - (47a0330) - dcog989
- fall back to paru when yay is unavailable in install-apps - (3d89983) - dcog989
- add last-installed pacman log viewer - (0a18d30) - dcog989
- stale.sh, lists untouched content - (ecb0472) - dcog989
- music tools - (e041dc7) - dcog989
- system health-check.sh - (6b078c3) - dcog989
- add opencode-maintenance.sh - (cde8eeb) - dcog989
- add big-files - (4f54196) - dcog989
#### Bug Fixes
- (**big-files**) batch stat calls and use shared grouping - (4bebf26) - dcog989
- (**big-files**) group by first directory under the given base - (d0ac740) - dcog989
- (**big-files,long-files**) keep spaces and tabs in reported paths - (94bb05e) - dcog989
- (**dicmerge**) skip -back- profile backups - (119833f) - dcog989
- (**dicmerge**) match inline Codebook words arrays - (8f0690f) - dcog989
- (**dicmerge**) report failures and stop double scanning - (70d743a) - dcog989
- (**dicmerge**) make write-back lossless - (07b3ae4) - dcog989
- (**dicmerge**) use SPDX license expression in pyproject - (90bde9a) - dcog989
- (**flac-conversion**) check resampled levels and close the remaining gaps - (5b19205) - dcog989
- (**flac-conversion**) copy tags from the source's Vorbis comment block, not ffprobe - (988fb0b) - dcog989
- (**flac-conversion**) report scan and verify progress per file, not every 500 - (fdbb7fe) - dcog989
- (**flac-conversion**) drop the trailing ID3v1 tag when only wrappers change - (a24ef67) - dcog989
- (**flac-conversion**) report the real file size in the truncated-FLAC message - (fa65a8d) - dcog989
- (**flac-conversion**) compare cover art by block length, not count - (22d8e26) - dcog989
- (**flac-conversion**) report a malformed job list instead of a traceback - (1194761) - dcog989
- (**flac-conversion**) refuse scan when --source is not a directory - (834d6d8) - dcog989
- (**flac-conversion**) fail verify on extra output tags, not only missing ones - (645be14) - dcog989
- (**flac-conversion**) compare output sample count against the rate-scaled source count in verify - (b111787) - dcog989
- (**flac-conversion**) check each converted output decodes before renaming it into place - (bee8f14) - dcog989
- (**flac-conversion**) decode each output with flac -t in verify - (3a3f2dd) - dcog989
- (**git-maintenance**) report gc failures and batch untracking - (3f99c3d) - dcog989
- (**git-maintenance**) size the shared object store for worktree repos - (02cf4b4) - dcog989
- (**git-maintenance**) stop git gc from expiring reflogs - (c387811) - dcog989
- (**git-maintenance**) call dry-run repos scanned, not optimized - (b1c6cbe) - dcog989
- (**health-check**) stop double-counting findings - (b003d0d) - dcog989
- (**health-check**) abort on an invalid ignore regex instead of hiding all findings - (5a51159) - dcog989
- (**health-check**) run privileged checks as root even with --no-sudo - (e020a51) - dcog989
- (**health-check**) keep the SMART failure flag per disk - (e46429c) - dcog989
- (**install-apps**) use pacman -Syu so the install cannot partial-upgrade - (ccd8950) - dcog989
- (**lact-gaming**) launch the local KopiaUI build, falling back to the packaged one - (ec41bd5) - dcog989
- (**lact-gaming**) keep state when a parked app fails to restart - (c8571f8) - dcog989
- (**lact-gaming**) read the session's Wayland socket instead of assuming wayland-0 - (03b58e8) - dcog989
- (**lact-gaming**) give the fallback launch environment a PATH - (a1ebef8) - dcog989
- (**lact-gaming**) stop parked apps before switching display mode - (75de4af) - dcog989
- (**lact-gaming**) launch restored apps with the KDE session environment - (c7434e6) - dcog989
- (**last-installed**) distinct colors for different elements - (6dee274) - dcog989
- (**last-installed**) always remove the temp repo list - (3b6b491) - dcog989
- (**last-installed**) reject a zero count instead of dividing by zero - (606b5e3) - dcog989
- (**long-files**) skip lock files - (e05bf2e) - dcog989
- (**long-files**) skip PDF files - (ae1b100) - dcog989
- (**long-files**) handle a zero line limit and use shared grouping - (b6cac00) - dcog989
- (**old-files**) parse tab-safe fields - (03a66ed) - dcog989
- (**opencode-maintenance**) keep age prune inside ROOTS and back up unattended - (d36b922) - dcog989
- (**opencode-maintenance**) flush the transcript before the script exits - (16ab3ea) - dcog989
- (**opencode-maintenance**) show dead paths in a dry run - (4e9bffb) - dcog989
- (**opencode-maintenance**) guard the prune SQL against schema drift - (e84f0d7) - dcog989
- (**opencode-maintenance**) cap the maintenance transcript like opencode's log - (4b514b4) - dcog989
- (**opencode-maintenance**) skip schema-dependent steps when a table is missing - (5da4256) - dcog989
- (**opencode-maintenance**) retarget pruning to session_v2 and vacuum by default - (4689c0f) - dcog989
- (**opencode-update**) wipe a fixed temp dir so interrupted runs cannot accumulate - (383bcfc) - dcog989
- (**opencode-update**) gate the up-to-date check on the desktop AppImage too - (0c06ace) - dcog989
- (**opencode-update**) download both assets before stopping the desktop app - (a6b0cbd) - dcog989
- (**refresh**) skip user-manager session when resolving root display env - (4cf52d7) - dcog989
- (**repoclean**) report real reclaimable cache space - (8682263) - dcog989
- (**repository-clean**) keep orphan configs and clean hidden cache entries - (2b2d71a) - dcog989
- (**repository-clean**) skip AUR cleanup during a build and stop claiming unverified removals - (d16eb32) - dcog989
- (**repository-clean**) remove leaked pacman download-* dirs before cache clean - (ac1b527) - dcog989
- (**repository-clean**) preview the cache prune at the keep count it uses - (ed9cf6e) - dcog989
- (**repository-clean**) never delete in-flight pacman download dirs - (bcf361d) - dcog989
- stop hardcoding the local user path and username - (4c70be9) - dcog989
- narrow the race between checking pacman and removing download dirs - (2c5ada4) - dcog989
- detect paccache and skip cache prune when missing - (1c2d7a8) - dcog989
- stop AUR clean from collapsing the keep-3 cache policy - (90e96aa) - dcog989
- stale uses 90 days - (4abfdf2) - dcog989
#### Performance
- (**flac-conversion**) default to 8 workers and parallelise scan and verify - (2ff2f38) - dcog989
- (**flac-conversion**) copy the audio stream for ID3v2-only rewrites - (24e681a) - dcog989
- (**git-maintenance**) keep the dry run cheap and move the repack estimate to -e - (eb597d6) - dcog989
- (**git-maintenance**) read tracked+ignored files in one git call - (c9ddba5) - dcog989
#### Documentation
- (**old-files**) use only -d for directory mode - (3de47b1) - dcog989
- (**readme**) link each Contents entry to its section - (0c11ea5) - dcog989
- (**readme**) sync script names and symlink install instructions - (9f62d92) - dcog989
- (**update-opencode**) add function header comment - (38f8a2f) - dcog989
- describe the prune, backup and cache changes - (f886e25) - dcog989
- agents.md refined - (39536e6) - dcog989
- agents.md refined - (4abc70e) - dcog989
- agents.md refined - (eeefb64) - dcog989
- tighten README prose to match the terse Contents style - (91d8db1) - dcog989
- corrected, refined - (83c9c84) - dcog989
- agents refined - (1bd4c67) - dcog989
- explain opencode-maintenance settings and fix DO_VACUUM example - (c550cdf) - dcog989
- tidy, condense - (7d1f8ee) - dcog989
- readme - remove monitor-refresh - (5ac7eba) - dcog989
- fix readme instructions to run sh without extension - (c9d1ef6) - dcog989
- agents.md refined - (1c92238) - dcog989
- agents.md refined - (511c329) - dcog989
- sync AGENTS.md key files and monitor-refresh usage with actual scripts - (5d930a1) - dcog989
- reformat readme - (c93ab67) - dcog989
- updates for refresh changes - (0cd0705) - dcog989
#### CI
- syntax-check the shell and fish scripts - (4b14e3c) - dcog989
#### Refactoring
- (**big-files**) give the line threshold a name shared by both awks - (e9423cf) - dcog989
- (**dicmerge**) drop redundant scanner wrapper - (e4c48e6) - dcog989
- (**file-scans**) keep big-files and long-files standalone - (d551aec) - dcog989
- (**file-scans**) add shared project grouping helper - (b04f994) - dcog989
- (**lact-gaming**) restore captured refresh mode and generalize app table - (704a735) - dcog989
- (**old-files**) rename from stale, make directory listing opt-in - (43cb7f0) - dcog989
- (**scripts**) detect text files by content in long-files - (76c19a6) - dcog989
- (**stale**) port stale.sh to a fish function - (8e1d243) - dcog989
#### Chores
- (**deps**) bump astral-sh/setup-uv from 10.3.0 to 10.3.3 - (4416d52) - dependabot[bot]
- (**dicmerge**) use 3.14 file_digest, Path.move and argparse suggestions - (41b4a4f) - dcog989
- (**dicmerge**) import standalone project into monorepo - (1cd24be) - dcog989
- (**music**) delete the unverified 48k mover - (09fb450) - dcog989
- (**scripts**) add cocogitto config and commit-msg hook - (01801f5) - dcog989
- gitignore tidy - (317db5b) - dcog989
- bump v0.7.3 - (359726b) - dcog989
- bump v0.7.2 - (e02b17d) - dcog989
- bump v0.7.1 - (80b2c7f) - dcog989
- delete unused opencode-update.fish - (2ad5fc8) - dcog989
- delete monitor-refresh.sh, now baked in to lact-gaming - (2251e09) - dcog989
- rename 'maint' - (72a908a) - dcog989
- rename repoclean - (d740cda) - dcog989
- rename update-opencode - (b302d1b) - dcog989
- format - (b7fe8a4) - dcog989
- rename refresh.sh - (e576b66) - dcog989
- initial commit - (c11c722) - dcog989

- - -

Changelog generated by [cocogitto](https://github.com/cocogitto/cocogitto).

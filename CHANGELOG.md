# Changelog

All notable changes to Tickler, generated from the commits by [cocogitto](https://github.com/cocogitto/cocogitto).

- - -

## [v0.29.0](https://github.com/PixiBixi/tickler/compare/v0.28.0..v0.29.0) - 2026-12-30
#### Features
- (**app**) suggest reminders for open MRs, PRs and issues - ([ee8441e](https://github.com/PixiBixi/tickler/commit/ee8441eee99593650db3a8a1938ce318bc4392d7)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) close reminders whose links are finished - ([c72a965](https://github.com/PixiBixi/tickler/commit/c72a96559f5ebeb97f186d3031ad92f793629100)) - [@PixiBixi](https://github.com/PixiBixi)

- - -

## [v0.28.0](https://github.com/PixiBixi/tickler/compare/v0.27.0..v0.28.0) - 2026-12-30
#### Features
- (**settings**) redesign Settings as a sidebar with cards - ([9442b92](https://github.com/PixiBixi/tickler/commit/9442b922b83034c3fccf1fe86ae8dae623047027)) - [@PixiBixi](https://github.com/PixiBixi)

- - -

## [v0.27.0](https://github.com/PixiBixi/tickler/compare/v0.26.0..v0.27.0) - 2026-12-30
#### Features
- (**onboarding**) show the setup assistant one step per screen - ([35baa92](https://github.com/PixiBixi/tickler/commit/35baa92566b03ec64c6ad3d76ecf832ee3122b11)) - [@PixiBixi](https://github.com/PixiBixi)

- - -

## [v0.26.0](https://github.com/PixiBixi/tickler/compare/v0.25.0..v0.26.0) - 2026-12-30
#### Features
- (**calendar**) add an optional prefix to event titles - ([29c6a0f](https://github.com/PixiBixi/tickler/commit/29c6a0f9a49420fab5193dae1df148b521bbf547)) - [@PixiBixi](https://github.com/PixiBixi)
#### Bug Fixes
- (**deps**) update dependency astro to v7.5.3 - ([613516e](https://github.com/PixiBixi/tickler/commit/613516e9cdcb88a527ab300f125a614f3c491a40)) - renovate[bot]

- - -

## [v0.25.0](https://github.com/PixiBixi/tickler/compare/v0.24.1..v0.25.0) - 2026-12-26
#### Features
- (**app**) start background runs only when allowed in Settings - ([951014d](https://github.com/PixiBixi/tickler/commit/951014d30b840a26a7b8704a33a3248b0b2041c3)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) offer Undo after deleting a reminder - ([db53b98](https://github.com/PixiBixi/tickler/commit/db53b98cca16b8f17793dc02fb8a54a075441dad)) - [@PixiBixi](https://github.com/PixiBixi)
- (**store**) restore a deleted reminder - ([7adbb52](https://github.com/PixiBixi/tickler/commit/7adbb52b3619ed35aa54ae7c35a28d043ce0f7d8)) - [@PixiBixi](https://github.com/PixiBixi)
#### Bug Fixes
- (**app**) refuse a tickler://open link whose id cannot be a reminder id - ([a423d05](https://github.com/PixiBixi/tickler/commit/a423d0532a75557386b23e2ee1a3decaa480e26f)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) show the Markdown hint of the notes in the app language - ([96b95fc](https://github.com/PixiBixi/tickler/commit/96b95fc438f7b41337cab21904ecb5b27d07b3d6)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) set a new deadline only once it is saved in the popover - ([ae4410e](https://github.com/PixiBixi/tickler/commit/ae4410e1922322eaf6913473abfda694a7374a29)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) load the live status of a link added while the detail pane is open - ([6a91a98](https://github.com/PixiBixi/tickler/commit/6a91a98d3501853cd52b912d5c658ca32d2eec45)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) disable Resume Session and Mark Done behind a sheet - ([c649be1](https://github.com/PixiBixi/tickler/commit/c649be1c0f0d268b334602eb9869d2dcbdc5ed34)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) open only http, https and tickler links from a run report - ([c325a19](https://github.com/PixiBixi/tickler/commit/c325a19b47e8264b87eaca7f93daa51590c175fa)) - [@PixiBixi](https://github.com/PixiBixi)
- (**calendar**) trust an event marker only where Tickler wrote it - ([1838142](https://github.com/PixiBixi/tickler/commit/1838142f7a3fd10afbef15ddd42e3f1443e17ae5)) - [@PixiBixi](https://github.com/PixiBixi)
- (**claude-args**) refuse --add-dir on the disk root or the home folder - ([f9654b8](https://github.com/PixiBixi/tickler/commit/f9654b8951cdb5136ae826c33450bed13dc6cc73)) - [@PixiBixi](https://github.com/PixiBixi)
- (**cli**) print skipped Apple Reminders names display-safe - ([826e88b](https://github.com/PixiBixi/tickler/commit/826e88b8bca7b19bbced177971e300ffb6cee097)) - [@PixiBixi](https://github.com/PixiBixi)
- (**dates**) refuse a date the database cannot read back - ([869445f](https://github.com/PixiBixi/tickler/commit/869445faee7452c12e891d9c81b92d7c23799825)) - [@PixiBixi](https://github.com/PixiBixi)
- (**hook**) keep the members the owner set on the hook entry - ([d3307e3](https://github.com/PixiBixi/tickler/commit/d3307e3724f69bd1a3f744a3855605bcdf5e7aff)) - [@PixiBixi](https://github.com/PixiBixi)
- (**hook**) refuse deeply nested settings instead of crashing - ([4c387ae](https://github.com/PixiBixi/tickler/commit/4c387aeacd52f3c50d29f4f21cdc8656aeea98e1)) - [@PixiBixi](https://github.com/PixiBixi)
- (**hook**) bound digest titles in scalars and neutralize angle brackets - ([74a5b50](https://github.com/PixiBixi/tickler/commit/74a5b504126efdab7785b1d3431be6a7c28631a9)) - [@PixiBixi](https://github.com/PixiBixi)
- (**live**) bound the size of the files read by name - ([627b38a](https://github.com/PixiBixi/tickler/commit/627b38a43ded6b0df6068f7a347917502ebf0316)) - [@PixiBixi](https://github.com/PixiBixi)
- (**live**) reject . and .. as a project or owner segment - ([daa3567](https://github.com/PixiBixi/tickler/commit/daa356700e59ebc72ceef837a54ce30684e46557)) - [@PixiBixi](https://github.com/PixiBixi)
- (**resume**) bring a terminal forward when its pane is only a guess - ([174453d](https://github.com/PixiBixi/tickler/commit/174453dc257b51757f376b5d7247d11b279d3d20)) - [@PixiBixi](https://github.com/PixiBixi)
- (**resume**) never type a control character into the terminal - ([886dcbf](https://github.com/PixiBixi/tickler/commit/886dcbf1496f746f80e85fda63880b75dfdd51d8)) - [@PixiBixi](https://github.com/PixiBixi)
- (**series**) add one missed occurrence after a long gap, not one per day - ([440b6f3](https://github.com/PixiBixi/tickler/commit/440b6f374512bf3890c3cf9dba8256e77b7ba208)) - [@PixiBixi](https://github.com/PixiBixi)
- (**series**) cap the run count of a series bound - ([a7ad263](https://github.com/PixiBixi/tickler/commit/a7ad263e8e2a9f87dc15b824caa46953529c6f51)) - [@PixiBixi](https://github.com/PixiBixi)
- (**store**) refuse a resume prompt over 8000 characters - ([d7fac1b](https://github.com/PixiBixi/tickler/commit/d7fac1be4775342ae0f7049c82054c3e90679232)) - [@PixiBixi](https://github.com/PixiBixi)
- (**store**) purge soft-deleted reminders after the log retention - ([75ed4bb](https://github.com/PixiBixi/tickler/commit/75ed4bb95189dff9ee88f00194380efd7d905220)) - [@PixiBixi](https://github.com/PixiBixi)
- (**store**) keep the database private to its owner - ([4bbe3a4](https://github.com/PixiBixi/tickler/commit/4bbe3a4a45d06601dc4341328f9f4fe927c7dee0)) - [@PixiBixi](https://github.com/PixiBixi)
- (**store**) close a reminder only when it is still open - ([7376b19](https://github.com/PixiBixi/tickler/commit/7376b19cca44808b2109f0eb6c3e779cfbb31d5d)) - [@PixiBixi](https://github.com/PixiBixi)
- (**store**) record a skipped run only for the due date it was decided on - ([0c9f504](https://github.com/PixiBixi/tickler/commit/0c9f5048343c01ce249c7dc309dae93b396626d8)) - [@PixiBixi](https://github.com/PixiBixi)
- (**triggers**) refuse control and format characters in a jira status - ([c504101](https://github.com/PixiBixi/tickler/commit/c504101100a50fe3b982ff9ab8ee9ea3b2e202db)) - [@PixiBixi](https://github.com/PixiBixi)
- (**upgrade**) keep an edited skill instead of failing the upgrade - ([9fd3c13](https://github.com/PixiBixi/tickler/commit/9fd3c13846569c62e56fec67b71a7a13c6448d87)) - [@PixiBixi](https://github.com/PixiBixi)
#### Performance Improvements
- (**app**) keep the project color index instead of sorting per row - ([0453860](https://github.com/PixiBixi/tickler/commit/04538600a344f8bea3d154b4dc7694925635bcdb)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) give the repeating timers a tolerance - ([e035d77](https://github.com/PixiBixi/tickler/commit/e035d770e7b1902508505b611675aa8bc0c528d2)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) check conflicts on the reminders reload already holds - ([fdb3214](https://github.com/PixiBixi/tickler/commit/fdb3214293041c5bdf662b97ee91e132ebf11c69)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) reconcile from the minute tick only when something moved - ([672c7bf](https://github.com/PixiBixi/tickler/commit/672c7bf5c5d4e6611f0704370f1eb006cbcdb6cc)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) scan only the session the detail card shows - ([42caf66](https://github.com/PixiBixi/tickler/commit/42caf663478415181f60ee8ba3720d7270bb4d01)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) skip a reload when nothing was committed and top up series off the main actor - ([ba3d8b9](https://github.com/PixiBixi/tickler/commit/ba3d8b91cd49aa7374728395a2f76dcf2a56e445)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) parse the typed date once per redraw of the reschedule panel - ([b37c1fb](https://github.com/PixiBixi/tickler/commit/b37c1fbc0693fabcff9be2b862ad7f37aa01fe77)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) compute the visible groups once per list redraw - ([615dca3](https://github.com/PixiBixi/tickler/commit/615dca39bac75585571078e0ca047703a7a86db7)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) group the reminders once for the day strip - ([758deff](https://github.com/PixiBixi/tickler/commit/758defff4fb7e49f2c4317db2e18ed5525662395)) - [@PixiBixi](https://github.com/PixiBixi)
- (**calendar**) list and sort the calendars once - ([be09937](https://github.com/PixiBixi/tickler/commit/be09937d08cd8a44b89c763d6744618f0e948ec0)) - [@PixiBixi](https://github.com/PixiBixi)
- (**cli**) read the last run and the series once in show --json - ([d9a7ff0](https://github.com/PixiBixi/tickler/commit/d9a7ff06a24698edbd83a131a68d05313485a06b)) - [@PixiBixi](https://github.com/PixiBixi)
- (**cli**) give the status line git lookups a one-second budget - ([dcd3a8c](https://github.com/PixiBixi/tickler/commit/dcd3a8c8a7a6992a1d4f12328a65e83a1eced62b)) - [@PixiBixi](https://github.com/PixiBixi)
- (**hook**) read the database read-only at session start and on completion - ([db20c45](https://github.com/PixiBixi/tickler/commit/db20c45537ea412556988dd373872ef8a5db5589)) - [@PixiBixi](https://github.com/PixiBixi)
- (**links**) build the link detector once - ([5c0f90c](https://github.com/PixiBixi/tickler/commit/5c0f90ca8e8912e435c68fa50d541f808d480046)) - [@PixiBixi](https://github.com/PixiBixi)
- (**live**) build the status fetcher once per refresh and forget dropped links - ([ece0609](https://github.com/PixiBixi/tickler/commit/ece0609b55dce7d8df052464a2506216c268eecc)) - [@PixiBixi](https://github.com/PixiBixi)
- (**live**) pause a login shell fallback that never answered - ([d77bb9c](https://github.com/PixiBixi/tickler/commit/d77bb9c2315e0d2190adcfad931652cc0c856d4f)) - [@PixiBixi](https://github.com/PixiBixi)
- (**resume**) ask each terminal once whether it runs - ([266cc0e](https://github.com/PixiBixi/tickler/commit/266cc0e6a90cd33df8e5187c8792897920a49d10)) - [@PixiBixi](https://github.com/PixiBixi)
- (**schedule**) ignore calendar changes when no busy calendar is chosen - ([6850509](https://github.com/PixiBixi/tickler/commit/6850509fdef0e8aa281724027dbfe7d0ccbab84c)) - [@PixiBixi](https://github.com/PixiBixi)
- (**schedule**) check conflicts on the reminders the caller holds - ([15e3641](https://github.com/PixiBixi/tickler/commit/15e364153047c0c71876124edb7515264dd51a9b)) - [@PixiBixi](https://github.com/PixiBixi)
- (**store**) index the done list - ([bb0393d](https://github.com/PixiBixi/tickler/commit/bb0393dd2f105deaef0bd50ac69b6ff5e866bc88)) - [@PixiBixi](https://github.com/PixiBixi)
#### Refactoring
- (**app**) register the main window opener in one place - ([0e64010](https://github.com/PixiBixi/tickler/commit/0e64010f461801b47bba7fe226c8a09d11324803)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) define the notification settings URL once - ([56ff05d](https://github.com/PixiBixi/tickler/commit/56ff05df6738687d641fb3b68c90d968073d0231)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) fold the two auto-run toggles into one view - ([8d7bf02](https://github.com/PixiBixi/tickler/commit/8d7bf02995e837b3d6d1bc7f4f88cebb2c4c7e21)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) share the app language date parser - ([2a37170](https://github.com/PixiBixi/tickler/commit/2a37170480492f492d9717b3604f59cdd606e44f)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) share the quick pick chips of the new reminder and reschedule panels - ([fdb36f4](https://github.com/PixiBixi/tickler/commit/fdb36f49a0f6c7c20ff4ff38ad3b249d953f757f)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) name the terminals of Settings from TerminalChoice - ([2517f9f](https://github.com/PixiBixi/tickler/commit/2517f9f70798212be5e2e99975c5167354c2ad0e)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) share the live status tool switch with the setup assistant - ([8919d17](https://github.com/PixiBixi/tickler/commit/8919d17aa4312dbd4d98982601e8dccf3a3f8f89)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) share the calendar picker and access button with the setup assistant - ([e2d5f78](https://github.com/PixiBixi/tickler/commit/e2d5f7897901f8a9bf20c88586ba8ec8598df2c6)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) pass the sidebar row title as a Text - ([750ec9f](https://github.com/PixiBixi/tickler/commit/750ec9f2ce751afabb6f10a39d381d03d95e6d25)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) require the title of the session start hook row - ([e0bd72d](https://github.com/PixiBixi/tickler/commit/e0bd72d793727c0edd28ade9f0a628adc7472f4f)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) drop the unused compact form of the snooze menu - ([95b0fd5](https://github.com/PixiBixi/tickler/commit/95b0fd50b973fb59c69fe6c0a95b05dd3c0501ce)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) drop the chip form of the detail summary cells - ([338c526](https://github.com/PixiBixi/tickler/commit/338c52661ce77626d5c9b21d680187851c072017)) - [@PixiBixi](https://github.com/PixiBixi)
- (**dates**) drop the DateGrammar protocol and its unused injection - ([5a698dc](https://github.com/PixiBixi/tickler/commit/5a698dc19bb4c651347d98d630df442412da2504)) - [@PixiBixi](https://github.com/PixiBixi)
- (**process**) run background runs through the shared supervisor - ([fd2e859](https://github.com/PixiBixi/tickler/commit/fd2e859c450d9d09067adaf05c3c1fd750dedd46)) - [@PixiBixi](https://github.com/PixiBixi)
- (**resume**) scan running sessions without a terminal driver - ([c891b68](https://github.com/PixiBixi/tickler/commit/c891b68ae9be79bf27643fbaa0a0484c1123e914)) - [@PixiBixi](https://github.com/PixiBixi)
- (**resume**) drop a test-only helper and two duplicates - ([82c44a2](https://github.com/PixiBixi/tickler/commit/82c44a2b448afa4802b370f59606e1a606ec72a1)) - [@PixiBixi](https://github.com/PixiBixi)
- (**schedule**) drop the late and unplaced sets nobody reads - ([0335662](https://github.com/PixiBixi/tickler/commit/03356622c5583077ec1c871ddfbba83332d00ac6)) - [@PixiBixi](https://github.com/PixiBixi)
- (**store**) drop the store members only tests called - ([713dc67](https://github.com/PixiBixi/tickler/commit/713dc6737a9f0db5050d32dcd25eeb5a0c21894c)) - [@PixiBixi](https://github.com/PixiBixi)
- build the fixed English date format in one place - ([d9aa660](https://github.com/PixiBixi/tickler/commit/d9aa660f0642000949b38e0b316db325a6613634)) - [@PixiBixi](https://github.com/PixiBixi)

- - -

## [v0.24.1](https://github.com/PixiBixi/tickler/compare/v0.24.0..v0.24.1) - 2026-12-21
#### Bug Fixes
- (**links**) refuse a --link that is not an http or https URL - ([d8f3c9a](https://github.com/PixiBixi/tickler/commit/d8f3c9a94b864f7e5ee406bab9c71548d125e004)) - [@PixiBixi](https://github.com/PixiBixi)
- (**resume**) type a line every shell reads in iTerm2 and Ghostty - ([8c9783b](https://github.com/PixiBixi/tickler/commit/8c9783b4ed323ddfcd669f6f04e96c8df318ff1b)) - [@PixiBixi](https://github.com/PixiBixi)
- (**update**) bound the whole update check download - ([28fc06a](https://github.com/PixiBixi/tickler/commit/28fc06ad9de7f4cd0d393a7c15815569917f483b)) - [@PixiBixi](https://github.com/PixiBixi)
#### Performance Improvements
- (**store**) read only the runs and series a reload shows - ([da6cb34](https://github.com/PixiBixi/tickler/commit/da6cb348bb73faa0b404b9dba8ab9cc5694da4bc)) - [@PixiBixi](https://github.com/PixiBixi)

- - -

## [v0.24.0](https://github.com/PixiBixi/tickler/compare/v0.23.1..v0.24.0) - 2026-12-21
#### Features
- (**app**) check for updates and install them through Homebrew - ([477a1e9](https://github.com/PixiBixi/tickler/commit/477a1e950d3e673c27e10aa51ad09628fbfcd44b)) - [@PixiBixi](https://github.com/PixiBixi)
- (**cli**) add tickler upgrade - ([19d05d0](https://github.com/PixiBixi/tickler/commit/19d05d0fb9f6d84d213d24bf1b65fa70a8408825)) - [@PixiBixi](https://github.com/PixiBixi)
- (**hook**) announce an available update in the session digest - ([1668453](https://github.com/PixiBixi/tickler/commit/1668453210f1c0a2af7551d5f664245ca0a3679a)) - [@PixiBixi](https://github.com/PixiBixi)
- (**update**) upgrade through Homebrew and reinstall the skill - ([01f0dc6](https://github.com/PixiBixi/tickler/commit/01f0dc61be1a9917395fef7275e5d95ba9563f3a)) - [@PixiBixi](https://github.com/PixiBixi)
- (**update**) check the latest version from the tap or the releases - ([a4cfba4](https://github.com/PixiBixi/tickler/commit/a4cfba4dfaa589aeb4e5f9c9b2040de440d97c72)) - [@PixiBixi](https://github.com/PixiBixi)
- (**update**) add release version, install channel and update files - ([63d1733](https://github.com/PixiBixi/tickler/commit/63d17334a5435b7dc4231dbf00b8fd680ac43762)) - [@PixiBixi](https://github.com/PixiBixi)
#### Bug Fixes
- (**deps**) update dependency astro to v7.5.2 - ([9854c15](https://github.com/PixiBixi/tickler/commit/9854c15666b7ece7a6ead9e5e7b91e19a88c17f7)) - renovate[bot]
- (**update**) quit and reopen the app around an upgrade - ([c8d8fb1](https://github.com/PixiBixi/tickler/commit/c8d8fb1bde54e784ebb8bf71770334a4a29e48b8)) - [@PixiBixi](https://github.com/PixiBixi)

- - -

## [v0.23.1](https://github.com/PixiBixi/tickler/compare/v0.23.0..v0.23.1) - 2026-12-19
#### Bug Fixes
- (**live**) count only approvals the MR rules accept - ([c9207c5](https://github.com/PixiBixi/tickler/commit/c9207c5740878c48f6f57ddc4945c10ceb7410ae)) - [@PixiBixi](https://github.com/PixiBixi)

- - -

## [v0.23.0](https://github.com/PixiBixi/tickler/compare/v0.22.0..v0.23.0) - 2026-12-19
#### Features
- (**site**) French demo video on the French page - ([905f193](https://github.com/PixiBixi/tickler/commit/905f193b03509f766923f4be23ea4629da504ede)) - [@PixiBixi](https://github.com/PixiBixi)
- (**site**) new demo video, poster and crops - ([c7e639a](https://github.com/PixiBixi/tickler/commit/c7e639acc2fbe1165bd5b629d5f3ee05f8299d05)) - [@PixiBixi](https://github.com/PixiBixi)
- (**site**) graphite palette of the new app design - ([9e32157](https://github.com/PixiBixi/tickler/commit/9e32157e73996ab8e77b8ace2b60d79cc58f1b69)) - [@PixiBixi](https://github.com/PixiBixi)
#### Bug Fixes
- (**site**) intro title card as the demo poster - ([3bf6b88](https://github.com/PixiBixi/tickler/commit/3bf6b881a984615de6ccec191d3ecbc6cba9ff25)) - [@PixiBixi](https://github.com/PixiBixi)

- - -

## [v0.22.0](https://github.com/PixiBixi/tickler/compare/v0.21.0..v0.22.0) - 2026-12-18
#### Features
- (**app**) closer to the mockup - ([64c777f](https://github.com/PixiBixi/tickler/commit/64c777ffae7381deec6bb951a044bc78e987ac3b)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) summary grid in the detail pane - ([c7e2e54](https://github.com/PixiBixi/tickler/commit/c7e2e541c82f39dbf255de573978da94609f6623)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) calmer, denser main window - ([2cd76b2](https://github.com/PixiBixi/tickler/commit/2cd76b2ca06af0ffd4b80890d84025bf6a4b7a3d)) - [@PixiBixi](https://github.com/PixiBixi)

- - -

## [v0.21.0](https://github.com/PixiBixi/tickler/compare/v0.20.0..v0.21.0) - 2026-12-18
#### Features
- (**plugin**) show due reminders above the Claude Code prompt - ([e206593](https://github.com/PixiBixi/tickler/commit/e206593dce72e8f77c990c97fa49b933533a5f37)) - [@PixiBixi](https://github.com/PixiBixi)

- - -

## [v0.20.0](https://github.com/PixiBixi/tickler/compare/v0.19.0..v0.20.0) - 2026-12-18
#### Features
- (**cli**) add tickler statusline for the Claude Code status line - ([8fd5840](https://github.com/PixiBixi/tickler/commit/8fd584058c4d5068aa9a59adc2c392fe93e5c666)) - [@PixiBixi](https://github.com/PixiBixi)

- - -

## [v0.19.0](https://github.com/PixiBixi/tickler/compare/v0.18.1..v0.19.0) - 2026-12-18
#### Features
- (**app**) show a reminder's claude flags and launch with them - ([3fc0448](https://github.com/PixiBixi/tickler/commit/3fc0448da70de8da0c09118a70eb39a22e09701e)) - [@PixiBixi](https://github.com/PixiBixi)
- (**cli**) add --claude-arg to add and edit - ([b243794](https://github.com/PixiBixi/tickler/commit/b2437948cc79f49f706d26d4394e8a8067b2eeca)) - [@PixiBixi](https://github.com/PixiBixi)
- (**core**) let a reminder carry allowlisted claude flags - ([41f4e4f](https://github.com/PixiBixi/tickler/commit/41f4e4f66e55c4f919aae41f6a674b044249d95c)) - [@PixiBixi](https://github.com/PixiBixi)

- - -

## [v0.18.1](https://github.com/PixiBixi/tickler/compare/v0.18.0..v0.18.1) - 2026-12-18
#### Bug Fixes
- (**auto-run**) notify a waiting reminder at its fallback deadline - ([9adbad9](https://github.com/PixiBixi/tickler/commit/9adbad90b330d7871b738be86517b8e466633ce3)) - [@PixiBixi](https://github.com/PixiBixi)
- (**calendar**) keep mappings until mirrored events are removed - ([a0eed6b](https://github.com/PixiBixi/tickler/commit/a0eed6b86fbf86f7c6d80af58f7beb359ab35e27)) - [@PixiBixi](https://github.com/PixiBixi)
- (**notifications**) retry catch-up banners macOS refused - ([3083094](https://github.com/PixiBixi/tickler/commit/3083094ed22b79fecdec288ad88bcbb57c0506ce)) - [@PixiBixi](https://github.com/PixiBixi)
- (**release**) make the release publication safe to re-run - ([5af723f](https://github.com/PixiBixi/tickler/commit/5af723f8c88c6f90f744ebb77fb2ee715743d841)) - [@PixiBixi](https://github.com/PixiBixi)
- (**resume**) reject a registry record whose pid was reused - ([e5dbab5](https://github.com/PixiBixi/tickler/commit/e5dbab5e80db5f394b743ecf51a7848e056dc655)) - [@PixiBixi](https://github.com/PixiBixi)
- (**schedule**) clear a conflict badge once the overlap is resolved - ([d5064ee](https://github.com/PixiBixi/tickler/commit/d5064eed8cac1bab9b99031a109c03c519656c10)) - [@PixiBixi](https://github.com/PixiBixi)
- (**schedule**) keep a calendar change received during a busy refresh - ([dcc06da](https://github.com/PixiBixi/tickler/commit/dcc06dab31d9b5f2dce7e3d68f0fdb2535cbab0d)) - [@PixiBixi](https://github.com/PixiBixi)
- (**schedule**) post a new reminder's change after its placement - ([f7ff5e7](https://github.com/PixiBixi/tickler/commit/f7ff5e7b017574b6a2d699e41baf52d9f4bae518)) - [@PixiBixi](https://github.com/PixiBixi)
- (**site**) pin css-what 8.1 under svgo - ([fb1e109](https://github.com/PixiBixi/tickler/commit/fb1e109bc4722a9e959d7e53889f8e4d1b9f936e)) - [@PixiBixi](https://github.com/PixiBixi)
- (**site**) keep the copy button label on repeated clicks - ([fb72a4e](https://github.com/PixiBixi/tickler/commit/fb72a4ef7b8d425fe99d3e79a9ba8c24f4d40fbe)) - [@PixiBixi](https://github.com/PixiBixi)

- - -

## [v0.18.0](https://github.com/PixiBixi/tickler/compare/v0.17.0..v0.18.0) - 2026-12-18
#### Features
- (**app**) restyle the settings tabs - ([fec6375](https://github.com/PixiBixi/tickler/commit/fec63750493ceab3da4ee36c9d70969a65c73930)) - [@PixiBixi](https://github.com/PixiBixi)

- - -

## [v0.17.0](https://github.com/PixiBixi/tickler/compare/v0.16.0..v0.17.0) - 2026-12-18
#### Features
- (**calendar**) choose Free or Busy for calendar events - ([7ab0cef](https://github.com/PixiBixi/tickler/commit/7ab0cef308f2bb2204804b18bacc65f759b3e9b5)) - [@PixiBixi](https://github.com/PixiBixi)
#### Bug Fixes
- (**deps**) update dependency astro to v7.5.1 - ([d47f5ea](https://github.com/PixiBixi/tickler/commit/d47f5ea39023d1318dade4a0aec80f6dacc84fae)) - renovate[bot]

- - -

## [v0.16.0](https://github.com/PixiBixi/tickler/compare/v0.15.1..v0.16.0) - 2026-12-16

- - -

## [v0.15.1](https://github.com/PixiBixi/tickler/compare/v0.15.0..v0.15.1) - 2026-12-16
#### Features
- (**resume**) start a fresh session in the desktop app it was created from - ([bcc3e4e](https://github.com/PixiBixi/tickler/commit/bcc3e4e3e5ba1c84b160e8f20ba5f835ec249cd3)) - Sebastien Duval
#### Bug Fixes
- (**deps**) update dependency astro to v7.5.0 - ([b18fc79](https://github.com/PixiBixi/tickler/commit/b18fc7934eea035587422736de6e81ce7e38ebec)) - renovate[bot]
- (**notifications**) drop the week fields from the due trigger - ([5255b67](https://github.com/PixiBixi/tickler/commit/5255b67faadeac06a1209e80bea5a2a283287626)) - Sebastien Duval

- - -

## [v0.15.0](https://github.com/PixiBixi/tickler/compare/v0.14.2..v0.15.0) - 2026-12-11
#### Features
- (**app**) show and stop a series - ([451eb68](https://github.com/PixiBixi/tickler/commit/451eb688f74d69fb45ac8b57b4abfd7327ff15f9)) - [@PixiBixi](https://github.com/PixiBixi)
- (**cli**) recurring reminders - ([37ef833](https://github.com/PixiBixi/tickler/commit/37ef83313cb3cb6674ed8bb5713920918cce5143)) - [@PixiBixi](https://github.com/PixiBixi)
- (**series**) repeat rules and occurrence dates - ([1e812e0](https://github.com/PixiBixi/tickler/commit/1e812e096bd0ccef472743a96e194d0cb8d31a66)) - [@PixiBixi](https://github.com/PixiBixi)
- (**store**) edit and stop a series - ([0713c99](https://github.com/PixiBixi/tickler/commit/0713c9984d9cf35ed3bac33befe1080f0f19b990)) - [@PixiBixi](https://github.com/PixiBixi)
- (**store**) create series and keep their horizon - ([6d720ef](https://github.com/PixiBixi/tickler/commit/6d720ef3e957e1a4f1147a88e5427d10e92a77c6)) - [@PixiBixi](https://github.com/PixiBixi)
- (**store**) series table and skipped occurrences - ([649101a](https://github.com/PixiBixi/tickler/commit/649101acfa26fcdeef484be12a3bfbfdee68b523)) - [@PixiBixi](https://github.com/PixiBixi)
#### Bug Fixes
- (**app**) label a Monday to Friday series Every weekday - ([bd12490](https://github.com/PixiBixi/tickler/commit/bd124909d78f46fe61c7507a705728dd9dc1c971)) - [@PixiBixi](https://github.com/PixiBixi)
- (**series**) refill the dates a longer bound gives back - ([e049b2e](https://github.com/PixiBixi/tickler/commit/e049b2e09b9ac59256fb14df15ce7c280dc0be20)) - [@PixiBixi](https://github.com/PixiBixi)
- (**series**) keep the anchor day when only the time changes - ([f563204](https://github.com/PixiBixi/tickler/commit/f5632046eea68d735678fdfcac6e121754c1fb92)) - [@PixiBixi](https://github.com/PixiBixi)
- (**series**) check a series template as a one-occurrence edit - ([304e97d](https://github.com/PixiBixi/tickler/commit/304e97dea98564fbe98db847f8cdbcf27b46b4e0)) - [@PixiBixi](https://github.com/PixiBixi)
- (**series**) reach the first occurrence of a far series - ([8051502](https://github.com/PixiBixi/tickler/commit/805150219020a838eab0cb92594413d1076db4db)) - [@PixiBixi](https://github.com/PixiBixi)
- (**series**) never block a command on a failed top-up - ([ae14a5d](https://github.com/PixiBixi/tickler/commit/ae14a5d8c314583af649ca7c7e3d9241f40a1cf2)) - [@PixiBixi](https://github.com/PixiBixi)
- (**series**) keep one occurrence per day after a time change - ([b832e35](https://github.com/PixiBixi/tickler/commit/b832e35fcc33d04ebf71942af17b161335e22e08)) - [@PixiBixi](https://github.com/PixiBixi)
- (**series**) start a series and its --for bound at the first match - ([1057ff3](https://github.com/PixiBixi/tickler/commit/1057ff35ffc36088289ebb99fb9128765db91a5c)) - [@PixiBixi](https://github.com/PixiBixi)
- (**series**) compute occurrences from near the requested date - ([bf17105](https://github.com/PixiBixi/tickler/commit/bf171052570486498194b5312977683b155cfb18)) - [@PixiBixi](https://github.com/PixiBixi)
- (**series**) keep snoozed occurrences and the series day on a time edit - ([4d34776](https://github.com/PixiBixi/tickler/commit/4d34776c49c8a14eb4a3c3d84d768a8c903f955e)) - [@PixiBixi](https://github.com/PixiBixi)
#### Performance Improvements
- (**series**) read only the latest come-due date when skipping - ([bf193f2](https://github.com/PixiBixi/tickler/commit/bf193f220050c54f322a7d89dc9f72c68dacf47b)) - [@PixiBixi](https://github.com/PixiBixi)

- - -

## [v0.14.2](https://github.com/PixiBixi/tickler/compare/v0.14.1..v0.14.2) - 2026-12-07
#### Bug Fixes
- (**app**) log scheduler and notification errors - ([1d25b30](https://github.com/PixiBixi/tickler/commit/1d25b30f53fb4d5e0487ba4823c4d93a7c8e43be)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) demo mode removes the mirrored calendar events - ([591fb4b](https://github.com/PixiBixi/tickler/commit/591fb4bb5aa01f77055aa0cf2bc603bdcf9eddc5)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) show a database that failed to open - ([96b7cf9](https://github.com/PixiBixi/tickler/commit/96b7cf95df0d7d52945d8f4c151b515bfcf9ae60)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) stop background runs when the app quits - ([74bf000](https://github.com/PixiBixi/tickler/commit/74bf0003755740cc24a91db44b4049938aef6e4b)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) a waiting reminder on a disabled tool stays silent - ([f0b01a2](https://github.com/PixiBixi/tickler/commit/f0b01a2b2683e2fc2a2a85946be77e856a16ed95)) - [@PixiBixi](https://github.com/PixiBixi)
- (**auto-run**) cap concurrent background runs - ([447c3d6](https://github.com/PixiBixi/tickler/commit/447c3d6e3d37216732e8a5ff18e02e420a11e08e)) - [@PixiBixi](https://github.com/PixiBixi)
- (**auto-run**) recheck the due date before reserving an automatic run - ([99ef585](https://github.com/PixiBixi/tickler/commit/99ef58587ae2791f8d3f54011971cccd630ef568)) - [@PixiBixi](https://github.com/PixiBixi)
- (**calendar**) read the authorization status when syncing - ([615e1eb](https://github.com/PixiBixi/tickler/commit/615e1ebdaa7590e309118b9d7c37a7c6e6315c2b)) - [@PixiBixi](https://github.com/PixiBixi)
- (**cli**) print tool text through the display-safe filter - ([098cb90](https://github.com/PixiBixi/tickler/commit/098cb907aec28b98f576bfffbd416f06c625b3b3)) - [@PixiBixi](https://github.com/PixiBixi)
- (**cli**) refuse --fixed with --deadline on edit, and a deadline before the start - ([45320e9](https://github.com/PixiBixi/tickler/commit/45320e934cdd9ac2103743254cea4b7f27944296)) - [@PixiBixi](https://github.com/PixiBixi)
- (**cli**) bound config set default-duration by the working day - ([db89b98](https://github.com/PixiBixi/tickler/commit/db89b98321fb4b33af6a12ec002a55c606593678)) - [@PixiBixi](https://github.com/PixiBixi)
- (**cli**) store --cwd as an absolute path - ([8b524a3](https://github.com/PixiBixi/tickler/commit/8b524a3d60025ddd1a139a027a25c1f961f413db)) - [@PixiBixi](https://github.com/PixiBixi)
- (**cli**) refuse a bare date of today that resolves to a past time - ([53f23c1](https://github.com/PixiBixi/tickler/commit/53f23c13d97ce70cc7e3ba8677e6540fc45611c9)) - [@PixiBixi](https://github.com/PixiBixi)
- (**dates**) keep the wall-clock time in "in N days" and resolve February 29 - ([1ca9ceb](https://github.com/PixiBixi/tickler/commit/1ca9cebc897fa35e0577cf3335e22504f05a753b)) - [@PixiBixi](https://github.com/PixiBixi)
- (**deps**) update dependency astro to v7.4.14 - ([c4b57d0](https://github.com/PixiBixi/tickler/commit/c4b57d0b4b1886663d0a3c54e4c0fa905f761cd2)) - renovate[bot]
- (**deps**) update dependency groue/grdb.swift to from: "7.12.1" - ([35564f3](https://github.com/PixiBixi/tickler/commit/35564f3c7dd028c1787d5555f37a59f9b374653e)) - renovate[bot]
- (**deps**) update dependency astro to v7.4.13 - ([c6377c8](https://github.com/PixiBixi/tickler/commit/c6377c8ba8e4ad5284fce9b3899cefff227ef5b3)) - renovate[bot]
- (**hook**) edit the last duplicate key in the settings file - ([beebe5f](https://github.com/PixiBixi/tickler/commit/beebe5f9dbbb7567d90b6e21aa1298094d3d8a5b)) - [@PixiBixi](https://github.com/PixiBixi)
- (**links**) keep an explicit link that the old notes also contained - ([2bd0a55](https://github.com/PixiBixi/tickler/commit/2bd0a552203fdd2bbdfbc9e53b697d4da011ba04)) - [@PixiBixi](https://github.com/PixiBixi)
- (**live**) bound concurrent status fetches and skip the duplicate check on wake - ([be9839b](https://github.com/PixiBixi/tickler/commit/be9839b973c5c5b93d7d554bd8a212365526b7d3)) - [@PixiBixi](https://github.com/PixiBixi)
- (**live**) run the login shell fallback in zsh under a non-POSIX shell - ([dcfd127](https://github.com/PixiBixi/tickler/commit/dcfd1277e69bcbaedc4280934e91545e32baf0a2)) - [@PixiBixi](https://github.com/PixiBixi)
- (**live**) end the whole process group on timeout - ([2e292e1](https://github.com/PixiBixi/tickler/commit/2e292e142bb53f1341fc94d042b73ace1ec6c3cb)) - [@PixiBixi](https://github.com/PixiBixi)
- (**live**) query a Jira link only on the configured server - ([6bac5fe](https://github.com/PixiBixi/tickler/commit/6bac5feac8fb8fa4ec860b70eb380ab44f544924)) - [@PixiBixi](https://github.com/PixiBixi)
- (**live**) keep an environment token on its own GitLab host - ([f2b06b1](https://github.com/PixiBixi/tickler/commit/f2b06b14eb31ea0f29ea0b18bf8e4e471b8b00c6)) - [@PixiBixi](https://github.com/PixiBixi)
- (**notifications**) drop a conflict banner when its reminder moves - ([1591ef9](https://github.com/PixiBixi/tickler/commit/1591ef99c047a18182f1b425392cc9bef8e13463)) - [@PixiBixi](https://github.com/PixiBixi)
- (**notifications**) replace a pending request when the title, notes or links change - ([c9fcf80](https://github.com/PixiBixi/tickler/commit/c9fcf80a783e97af3d13ce5d1b54cb1a8a03cf97)) - [@PixiBixi](https://github.com/PixiBixi)
- (**renovate**) remove invalid runner manager - ([34aa6a1](https://github.com/PixiBixi/tickler/commit/34aa6a1b32efd26d2b1e5c75378d878f11837cc0)) - [@PixiBixi](https://github.com/PixiBixi)
- (**store**) edit writes in up to three transactions - ([9493e77](https://github.com/PixiBixi/tickler/commit/9493e774e0d1cae48637fdf1588a8cf320fd9463)) - [@PixiBixi](https://github.com/PixiBixi)
- (**triggers**) take the merge request and pull request number from the link - ([1b032f7](https://github.com/PixiBixi/tickler/commit/1b032f7eadfc3077550c231a75954babd128b4ce)) - [@PixiBixi](https://github.com/PixiBixi)
- (**triggers**) validate the remaining links after editing notes - ([75748ba](https://github.com/PixiBixi/tickler/commit/75748bae2c71ac793ed2a994a08ce22c4cb66bdb)) - [@PixiBixi](https://github.com/PixiBixi)
- run osascript and brew with a timeout and drained pipes - ([590e116](https://github.com/PixiBixi/tickler/commit/590e11666dc89e1c944a03b2d982fd6f15d0a9c5)) - [@PixiBixi](https://github.com/PixiBixi)
#### Performance Improvements
- (**app**) debounce external changes - ([c0df349](https://github.com/PixiBixi/tickler/commit/c0df34970224c865f171723d99a61097ad092115)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) reuse the island view and tick by the minute - ([126882d](https://github.com/PixiBixi/tickler/commit/126882dbdcd82984b2d81a6e1d94afd6d4c64cd0)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) popover grouping and a database read in a row body - ([cdd0cd3](https://github.com/PixiBixi/tickler/commit/cdd0cd396eee3536d73ae8905480c733926d591e)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) assign reloaded state only when it changed - ([36c79dc](https://github.com/PixiBixi/tickler/commit/36c79dc2680e98c1fcb8cda02c14f45fedcaeaff)) - [@PixiBixi](https://github.com/PixiBixi)
- (**cli**) open the database once in add, slot and config set - ([90f44fe](https://github.com/PixiBixi/tickler/commit/90f44fe3c96762533f79089390f9e3b5742459e6)) - [@PixiBixi](https://github.com/PixiBixi)
- (**schedule**) write the plan stamp before posting the change - ([1bd6403](https://github.com/PixiBixi/tickler/commit/1bd6403b60c22498e083ef53d1291203ff71b639)) - [@PixiBixi](https://github.com/PixiBixi)
- (**store**) load only the newest run of each reminder - ([7437435](https://github.com/PixiBixi/tickler/commit/74374353ecee025b2f7a7eeaf644578482270c3e)) - [@PixiBixi](https://github.com/PixiBixi)

- - -

## [v0.14.1](https://github.com/PixiBixi/tickler/compare/v0.14.0..v0.14.1) - 2026-11-30
#### Bug Fixes
- (**deps**) update dependency astro to v7.4.10 - ([aef6f48](https://github.com/PixiBixi/tickler/commit/aef6f487d22b76189c0227d205dcb7add43b78d9)) - renovate[bot]
- (**deps**) update dependency astro to v7.4.8 - ([cd27e9d](https://github.com/PixiBixi/tickler/commit/cd27e9d0386bede1988025289ca00a20b75a1217)) - renovate[bot]
- (**deps**) update dependency astro to v7.4.7 - ([20c9fb3](https://github.com/PixiBixi/tickler/commit/20c9fb3c7c5a53af0ab5e472543da33b6196a278)) - renovate[bot]
#### Performance Improvements
- (**app**) move calendar sync off the main actor with one commit per run - ([3f54267](https://github.com/PixiBixi/tickler/commit/3f54267b6ebd10d3d0694ddcf35ba64e04537389)) - [@PixiBixi](https://github.com/PixiBixi)
- (**schedule**) index blockers and skip replans whose inputs are unchanged - ([910b5c1](https://github.com/PixiBixi/tickler/commit/910b5c179ec7d8dd3d60ac72976a0010b534c4c2)) - [@PixiBixi](https://github.com/PixiBixi)
- (**store**) limit done reminders in SQL and batch list --json reads - ([67749eb](https://github.com/PixiBixi/tickler/commit/67749eb21b6020317dd6e34e71d73d3a56cd6667)) - [@PixiBixi](https://github.com/PixiBixi)

- - -

## [v0.14.0](https://github.com/PixiBixi/tickler/compare/v0.13.0..v0.14.0) - 2026-11-08
#### Features
- (**app**) scheduling settings and a one-column reminder detail - ([b69a95b](https://github.com/PixiBixi/tickler/commit/b69a95b559092cc884c3bc49f3df8561eb5a0501)) - [@PixiBixi](https://github.com/PixiBixi)
- (**cli**) scheduling flags and commands - ([d43a8cc](https://github.com/PixiBixi/tickler/commit/d43a8ccb5992f2be36d14113579e53b2374a3bea)) - [@PixiBixi](https://github.com/PixiBixi)
- (**core**) automatic scheduling of flexible reminders - ([9146ff4](https://github.com/PixiBixi/tickler/commit/9146ff44181bad771849eb480e95a6ddf52dc988)) - [@PixiBixi](https://github.com/PixiBixi)
#### Bug Fixes
- (**deps**) update dependency astro to v7.4.5 - ([7c92ade](https://github.com/PixiBixi/tickler/commit/7c92adeb18a5a63f9fafeac4b8e3f1f9c468b390)) - renovate[bot]
- (**deps**) update dependency groue/grdb.swift to from: "7.12.0" - ([b3ee707](https://github.com/PixiBixi/tickler/commit/b3ee707b8b79def485c14b85a810a11c8469a701)) - renovate[bot]

- - -

## [v0.13.0](https://github.com/PixiBixi/tickler/compare/v0.12.0..v0.13.0) - 2026-11-04
#### Features
- (**skill**) enforce a fresh resume and a handoff for late reminders from large sessions - ([ef1befe](https://github.com/PixiBixi/tickler/commit/ef1befe94ba653d9148d75c1cdd221d443b7483b)) - [@PixiBixi](https://github.com/PixiBixi)

- - -

## [v0.12.0](https://github.com/PixiBixi/tickler/compare/v0.11.0..v0.12.0) - 2026-11-04
#### Features
- (**app**) resume and auto-run fresh reminders in a new session - ([9c403ea](https://github.com/PixiBixi/tickler/commit/9c403eafdcfa6ac8277d7e43629d37b3a0d9c345)) - [@PixiBixi](https://github.com/PixiBixi)
- (**cli**) add --fresh to add and edit, route resume through it - ([2cf3658](https://github.com/PixiBixi/tickler/commit/2cf36586e87e007457fb03dc61bbe49d7d5bd2e8)) - [@PixiBixi](https://github.com/PixiBixi)
- (**planning**) let fresh auto-runs ignore the creating session - ([99486d7](https://github.com/PixiBixi/tickler/commit/99486d70bc0242b64d4752bb5cbd757165c88f3f)) - [@PixiBixi](https://github.com/PixiBixi)
- (**resume**) start a fresh session in the reminder's folder - ([aff8c0e](https://github.com/PixiBixi/tickler/commit/aff8c0e7728708e644aa5ee4a382a9138b7fdf53)) - [@PixiBixi](https://github.com/PixiBixi)
- (**skill**) offer --fresh for resumes from a handoff file - ([03c952d](https://github.com/PixiBixi/tickler/commit/03c952d549d3dc780656cfa0768c30db6ed42424)) - [@PixiBixi](https://github.com/PixiBixi)
- (**store**) record whether a reminder resumes in a fresh session - ([0037947](https://github.com/PixiBixi/tickler/commit/003794740f2b277d378be55549e53e22e1fb59ad)) - [@PixiBixi](https://github.com/PixiBixi)

- - -

## [v0.11.0](https://github.com/PixiBixi/tickler/compare/v0.10.1..v0.11.0) - 2026-11-03
#### Features
- (**resume**) open Claude desktop app sessions through its deep link - ([faf4700](https://github.com/PixiBixi/tickler/commit/faf4700f33dc55ba476f5429366567ee0576b4d8)) - Sebastien Duval
#### Bug Fixes
- (**deps**) update dependency astro to v7.4.4 - ([e57041f](https://github.com/PixiBixi/tickler/commit/e57041f3633a68579d2efcd27d04783bf3c7363e)) - renovate[bot]
- (**deps**) update dependency astro to v7.4.3 - ([7bf265f](https://github.com/PixiBixi/tickler/commit/7bf265f7bdfc0c510b8faf8f9ab4aa25642f5dcf)) - renovate[bot]
- (**resume**) fall back to the terminal when the desktop app cannot open - ([9020e07](https://github.com/PixiBixi/tickler/commit/9020e078fde28de9606ae6b0a674d79b3ce85d4f)) - Sebastien Duval

- - -

## [v0.10.1](https://github.com/PixiBixi/tickler/compare/v0.10.0..v0.10.1) - 2026-10-25
#### Bug Fixes
- (**auto-run**) apply the user's claude shell function - ([fd98863](https://github.com/PixiBixi/tickler/commit/fd988635c944799f3aeee4559993b3f965859e76)) - [@PixiBixi](https://github.com/PixiBixi)

- - -

## [v0.10.0](https://github.com/PixiBixi/tickler/compare/v0.9.2..v0.10.0) - 2026-10-25
#### Features
- (**app**) rework the auto-run detail pane - ([075c0a3](https://github.com/PixiBixi/tickler/commit/075c0a3f5cb9ba0177d93617b7d588f8110eb0e7)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) show auto-run state and results - ([9335704](https://github.com/PixiBixi/tickler/commit/93357048fc0b53035296587b39ae2260a1f379ac)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) run due auto-run reminders in the background - ([ba983b2](https://github.com/PixiBixi/tickler/commit/ba983b2e8d4cbb41acc94a4722d7710a720efdf0)) - [@PixiBixi](https://github.com/PixiBixi)
- (**auto-run**) run claude with cwd, timeout and cancel - ([6974e8a](https://github.com/PixiBixi/tickler/commit/6974e8a0f219a674e45b8dcf2da749075228e583)) - [@PixiBixi](https://github.com/PixiBixi)
- (**auto-run**) build the claude command and parse its result - ([2e93feb](https://github.com/PixiBixi/tickler/commit/2e93feb913c99a916db4425abc99209021055c24)) - [@PixiBixi](https://github.com/PixiBixi)
- (**cli**) configure auto-run and show the last run - ([57d4a0f](https://github.com/PixiBixi/tickler/commit/57d4a0fd9b3ee9e896f1d29b52234b211b6be5fc)) - [@PixiBixi](https://github.com/PixiBixi)
- (**planning**) decide auto-runs and keep them out of due notifications - ([77b4813](https://github.com/PixiBixi/tickler/commit/77b481334605ae6ef03eb3b130c84db194a2811e)) - [@PixiBixi](https://github.com/PixiBixi)
- (**skill**) offer auto-run for read-only checks - ([04cd7b7](https://github.com/PixiBixi/tickler/commit/04cd7b7390e9bca5348e6f891acf10c577447ef5)) - [@PixiBixi](https://github.com/PixiBixi)
- (**store**) record auto-run mode and runs - ([10508e0](https://github.com/PixiBixi/tickler/commit/10508e00edcda8171b0f227f6b23fcc24b763d55)) - [@PixiBixi](https://github.com/PixiBixi)
#### Bug Fixes
- (**app**) keep the selected row's date and verdict readable - ([c77d676](https://github.com/PixiBixi/tickler/commit/c77d6761491e0ecd95b6e9015dcb0f53204b0426)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) make the whole full-answer row toggle - ([0a72ae0](https://github.com/PixiBixi/tickler/commit/0a72ae0e0814c35799f124830f9f82afbea41f3d)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) show the last result and log run write failures - ([e42e330](https://github.com/PixiBixi/tickler/commit/e42e33082bb1ca290052888e3573ed2166c2fa56)) - [@PixiBixi](https://github.com/PixiBixi)
- (**auto-run**) send the report format in the prompt - ([370e1f5](https://github.com/PixiBixi/tickler/commit/370e1f5826b13e819cfae91e60dabbe31420519a)) - [@PixiBixi](https://github.com/PixiBixi)
- (**cli**) refuse a blank prompt with --auto-run - ([314081b](https://github.com/PixiBixi/tickler/commit/314081b6af46793694e1fced2a726686f9b97272)) - [@PixiBixi](https://github.com/PixiBixi)
- (**planning**) keep auto-run reminders out of the notch island - ([57bd40b](https://github.com/PixiBixi/tickler/commit/57bd40bd038456b52527486623ddd73687c7786a)) - [@PixiBixi](https://github.com/PixiBixi)
- (**planning**) keep run banners out of removals - ([2fc43fe](https://github.com/PixiBixi/tickler/commit/2fc43fe5e056d4506efdf11fb0e07297f3e2b714)) - [@PixiBixi](https://github.com/PixiBixi)
- (**store**) keep auto-run reminders runnable - ([2eec7f5](https://github.com/PixiBixi/tickler/commit/2eec7f57dedc848c4b0fab6df3f7afc85fd3ea3e)) - [@PixiBixi](https://github.com/PixiBixi)

- - -

## [v0.9.2](https://github.com/PixiBixi/tickler/compare/v0.9.1..v0.9.2) - 2026-10-21
#### Bug Fixes
- (**resume**) spawn the WezTerm tab next to the focused pane - ([d28f3a0](https://github.com/PixiBixi/tickler/commit/d28f3a09a7a7d282fad2e6e2909fa04033b0d969)) - [@PixiBixi](https://github.com/PixiBixi)

- - -

## [v0.9.1](https://github.com/PixiBixi/tickler/compare/v0.9.0..v0.9.1) - 2026-10-19
#### Bug Fixes
- (**app**) show a reopened session as running once claude starts - ([7ee0916](https://github.com/PixiBixi/tickler/commit/7ee091639bedfab0bfeb086b50b70bcdc4af876f)) - [@PixiBixi](https://github.com/PixiBixi)
- (**core**) retry a stalled status read after 15 s - ([91ef3b2](https://github.com/PixiBixi/tickler/commit/91ef3b28fcce0a2df784d2809a7c225e6c252334)) - [@PixiBixi](https://github.com/PixiBixi)
- (**core**) reach WezTerm through its live GUI sockets - ([13585d2](https://github.com/PixiBixi/tickler/commit/13585d22b40d05fd9cd03b52249565f9673f7494)) - [@PixiBixi](https://github.com/PixiBixi)

- - -

## [v0.9.0](https://github.com/PixiBixi/tickler/compare/v0.8.0..v0.9.0) - 2026-10-16
#### Features
- (**app**) let the user force a light or dark appearance - ([98f1f63](https://github.com/PixiBixi/tickler/commit/98f1f634ff4df85773b078f8c9db95f42a9c9667)) - [@PixiBixi](https://github.com/PixiBixi)

- - -

## [v0.8.0](https://github.com/PixiBixi/tickler/compare/v0.7.1..v0.8.0) - 2026-10-13
#### Features
- (**app**) show the next reminder in a pill under the notch - ([ba6609b](https://github.com/PixiBixi/tickler/commit/ba6609b2a2bd1b86195b76d58890fc03f968d3f7)) - [@PixiBixi](https://github.com/PixiBixi)
- (**core**) plan which reminder shows near the notch - ([fd02811](https://github.com/PixiBixi/tickler/commit/fd028115f4cf75938496c237334cfbcd76c11931)) - [@PixiBixi](https://github.com/PixiBixi)
#### Bug Fixes
- (**app**) reconcile on the minute tick - ([16cf020](https://github.com/PixiBixi/tickler/commit/16cf0207066f613f140d18b0b56fdafc901efce4)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) open only http, https and tickler links from notes - ([2386a08](https://github.com/PixiBixi/tickler/commit/2386a0819c7421c7ac301e41e0e43f17aa479de2)) - [@PixiBixi](https://github.com/PixiBixi)
- (**cli**) neutralize control characters in terminal output - ([1ff687f](https://github.com/PixiBixi/tickler/commit/1ff687fc54e482a47c95bb756367821e48ff3ced)) - [@PixiBixi](https://github.com/PixiBixi)
- (**live**) only query GitLab hosts glab is logged in to - ([0341411](https://github.com/PixiBixi/tickler/commit/0341411996e1141ef7fbcd9a502df0c75fae43e4)) - [@PixiBixi](https://github.com/PixiBixi)
- (**skill**) keep a symlinked SKILL.md linked on install - ([db8575b](https://github.com/PixiBixi/tickler/commit/db8575be594e88a005d6217cf5ab82e6c9fed947)) - [@PixiBixi](https://github.com/PixiBixi)
- (**store**) mark a reminder notified only at the due date it was decided on - ([0a9cb4c](https://github.com/PixiBixi/tickler/commit/0a9cb4cd9d5a2ccf626ded2e9e6200b45fd5c0c9)) - [@PixiBixi](https://github.com/PixiBixi)
- (**store**) sanitize resume prompts before they reach Claude - ([2bf7fb9](https://github.com/PixiBixi/tickler/commit/2bf7fb9ff75a1ad6ec986c084b07db5361c782d9)) - [@PixiBixi](https://github.com/PixiBixi)
- (**triggers**) refuse --when links the watcher cannot query - ([058e85c](https://github.com/PixiBixi/tickler/commit/058e85c74ab3377eec9b924fa48a13d0c89d3c9b)) - [@PixiBixi](https://github.com/PixiBixi)
- (**triggers**) wait for GitLab approval rules on approved - ([b36bc75](https://github.com/PixiBixi/tickler/commit/b36bc7522423db4ef596f354d40c5472d69e2124)) - [@PixiBixi](https://github.com/PixiBixi)
- (**triggers**) treat a locked merge request as merging, not closed - ([c0259fe](https://github.com/PixiBixi/tickler/commit/c0259fee25271e8e5a9e5e225057d883c8dad50c)) - [@PixiBixi](https://github.com/PixiBixi)

- - -

## [v0.7.1](https://github.com/PixiBixi/tickler/compare/v0.7.0..v0.7.1) - 2026-10-11
#### Bug Fixes
- (**skill**) never mark a reminder done to cancel it - ([fc8b590](https://github.com/PixiBixi/tickler/commit/fc8b590ce06c7e57bc7e0c6e25b920f32ea8cb82)) - [@PixiBixi](https://github.com/PixiBixi)

- - -

## [v0.7.0](https://github.com/PixiBixi/tickler/compare/v0.6.1..v0.7.0) - 2026-10-11
#### Features
- (**app**) split Settings into tabs - ([e1dcb2f](https://github.com/PixiBixi/tickler/commit/e1dcb2f6bad6b1aea0f4e3a55a2de6b2904abe5d)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) make the global shortcut configurable - ([c36e47e](https://github.com/PixiBixi/tickler/commit/c36e47e0e61f8062f3a577fee2ab8682645a47d8)) - [@PixiBixi](https://github.com/PixiBixi)
#### Bug Fixes
- (**app**) tell a refused keychain from a missing Jira token - ([72d5890](https://github.com/PixiBixi/tickler/commit/72d5890c6cbb0c5d29b4fb860396e53273222637)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) tidy French and English UI copy - ([405d3c9](https://github.com/PixiBixi/tickler/commit/405d3c9411c458624e55934029cb3417fd8cac78)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) use the app language for dates read by VoiceOver and drop a per-render formatter - ([1e8b115](https://github.com/PixiBixi/tickler/commit/1e8b11555f0a3af23c28b540cec264a4718b14fe)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) make menu bar rows reachable without a mouse - ([889d6ca](https://github.com/PixiBixi/tickler/commit/889d6cac84310fa8d77d31ca07d9aecc09fccfc7)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) cache formatters, label icon buttons, load state off body - ([e9dcb96](https://github.com/PixiBixi/tickler/commit/e9dcb96ef7ec61104b377b958c2781ccb32a2855)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) drop live status answers overtaken by a newer fetch - ([524be41](https://github.com/PixiBixi/tickler/commit/524be41fcacbc43a0bc843582836c6beda3eb538)) - [@PixiBixi](https://github.com/PixiBixi)
- (**core**) run external tools off the cooperative pool - ([aac52b9](https://github.com/PixiBixi/tickler/commit/aac52b905fb809317f92e3f9022bbc4483ecea2e)) - [@PixiBixi](https://github.com/PixiBixi)

- - -

## [v0.6.1](https://github.com/PixiBixi/tickler/compare/v0.6.0..v0.6.1) - 2026-10-08
#### Bug Fixes
- (**app**) fetch live statuses without a TaskGroup - ([f796a71](https://github.com/PixiBixi/tickler/commit/f796a71bc48aebe7e25cb5df0cc1cf6c9ae68b55)) - [@PixiBixi](https://github.com/PixiBixi)

- - -

## [v0.6.0](https://github.com/PixiBixi/tickler/compare/v0.5.0..v0.6.0) - 2026-10-07
#### Features
- (**cli**) show the digest summary in the terminal at session start - ([2786b23](https://github.com/PixiBixi/tickler/commit/2786b236c0cb9275442ab2d306afac0bb95758c8)) - [@PixiBixi](https://github.com/PixiBixi)
- (**core**) linked titles in the session digest and a summary line - ([96f38b7](https://github.com/PixiBixi/tickler/commit/96f38b70af387d821fc2ea6c320e3768f79100d8)) - [@PixiBixi](https://github.com/PixiBixi)

- - -

## [v0.5.0](https://github.com/PixiBixi/tickler/compare/v0.4.0..v0.5.0) - 2026-10-07
#### Features
- (**app**) tickler://view URLs and the session start hook in Settings - ([c6cdb13](https://github.com/PixiBixi/tickler/commit/c6cdb13f6114d6732f2cdf7b3b58c67911f4e54a)) - [@PixiBixi](https://github.com/PixiBixi)
- (**cli**) tickler hook session-start, install, status and uninstall - ([176e2ef](https://github.com/PixiBixi/tickler/commit/176e2eff3bea0aad6449f6cdaa327bb9deb8d39e)) - [@PixiBixi](https://github.com/PixiBixi)
- (**core**) the session digest of a repository's reminders - ([87a2eb1](https://github.com/PixiBixi/tickler/commit/87a2eb1ca47b29e94be384f9b6476674c3aaba84)) - [@PixiBixi](https://github.com/PixiBixi)
- (**core**) install the SessionStart hook in the Claude Code settings - ([bb132e8](https://github.com/PixiBixi/tickler/commit/bb132e8c3b9e6d03739414887b3acff012d84516)) - [@PixiBixi](https://github.com/PixiBixi)
- (**core**) an order-preserving JSON value for settings edits - ([3de0b12](https://github.com/PixiBixi/tickler/commit/3de0b12fa919466c8b9a6aaea3f4fb43f6e7547e)) - [@PixiBixi](https://github.com/PixiBixi)
#### Bug Fixes
- (**cli**) budget the hook's git lookups, test the current directory fallback - ([df2bd78](https://github.com/PixiBixi/tickler/commit/df2bd780447463706c8aaf0e578823b624557604)) - [@PixiBixi](https://github.com/PixiBixi)
- (**core**) bound the session digest, sanitize its texts, refuse a dangling settings symlink - ([3242535](https://github.com/PixiBixi/tickler/commit/32425356a330ae7298f8a1529bb6daacfa8ac9b5)) - [@PixiBixi](https://github.com/PixiBixi)
- (**core**) edit only Tickler's hook entry and harden the hook path - ([3444469](https://github.com/PixiBixi/tickler/commit/3444469714700f77e5d29d81d9d925c44557dd33)) - [@PixiBixi](https://github.com/PixiBixi)

- - -

## [v0.4.0](https://github.com/PixiBixi/tickler/compare/v0.3.0..v0.4.0) - 2026-10-06
#### Features
- (**app**) waiting group, trigger row and fired reason in notifications - ([50d407d](https://github.com/PixiBixi/tickler/commit/50d407daf7579be09585c04c9108c0030742cab8)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) watch waiting reminders and fire their triggers every 5 minutes - ([7350000](https://github.com/PixiBixi/tickler/commit/735000093e458eb60da7ed50fd3a97573614b1e7)) - [@PixiBixi](https://github.com/PixiBixi)
- (**cli**) show the trigger, the fired reason and the resume message on the card - ([c75758a](https://github.com/PixiBixi/tickler/commit/c75758a750a7518f50e9ed1f80944c85720c3aed)) - [@PixiBixi](https://github.com/PixiBixi)
- (**cli**) --when on add and edit, list --waiting, trigger fields in JSON - ([f886f2e](https://github.com/PixiBixi/tickler/commit/f886f2e8593e84882da7969833c8b366963a6331)) - [@PixiBixi](https://github.com/PixiBixi)
- (**core**) store a trigger and fire it once - ([f8b69a6](https://github.com/PixiBixi/tickler/commit/f8b69a68778c1d6c15faacdfdca11412f8a07abf)) - [@PixiBixi](https://github.com/PixiBixi)
- (**core**) evaluate a trigger against the live status of the links - ([21a0503](https://github.com/PixiBixi/tickler/commit/21a050313cf2dc2a67ecd657d8a5b94dd249d6f8)) - [@PixiBixi](https://github.com/PixiBixi)
- (**core**) trigger type with a default deadline - ([3d3e17b](https://github.com/PixiBixi/tickler/commit/3d3e17b558d5a30d56dfd8f4aa72e38d82d36fef)) - [@PixiBixi](https://github.com/PixiBixi)
#### Bug Fixes
- (**app**) fire only the evaluated trigger and fetch only the links it reads - ([8f6ce8e](https://github.com/PixiBixi/tickler/commit/8f6ce8e5d7c84899e5a427417450559f6cc3a06d)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) surface trigger write errors and rerun a check that arrived mid-flight - ([f3a1ef6](https://github.com/PixiBixi/tickler/commit/f3a1ef6316017dd141a6b5c4265952d1a1f819b3)) - [@PixiBixi](https://github.com/PixiBixi)
- (**cli**) check the trigger against the links an edit leaves - ([ae75534](https://github.com/PixiBixi/tickler/commit/ae7553438f7b2aa527d170ab3cac4164af17466c)) - [@PixiBixi](https://github.com/PixiBixi)
- (**core**) re-arm notification ids on trigger change and fire only the evaluated trigger - ([5ee43cc](https://github.com/PixiBixi/tickler/commit/5ee43ccc301f38ce79018f7d824329fbaccf1040)) - [@PixiBixi](https://github.com/PixiBixi)
- (**core**) prefix the kind in fired reasons and take the Jira key from the link - ([353edae](https://github.com/PixiBixi/tickler/commit/353edaead3f323cc3ee5e2540041b966066016d5)) - [@PixiBixi](https://github.com/PixiBixi)
- (**core**) time out a tool call that never returns - ([c5c2bf5](https://github.com/PixiBixi/tickler/commit/c5c2bf539397e7ff7a0ce77d96543ed5646d1cba)) - [@PixiBixi](https://github.com/PixiBixi)
- (**core**) build the Jira fired reason from fixed text only - ([fb462a2](https://github.com/PixiBixi/tickler/commit/fb462a2821769c85070aa4e42d1a76c691d3eed8)) - [@PixiBixi](https://github.com/PixiBixi)

- - -

## [v0.3.0](https://github.com/PixiBixi/tickler/compare/v0.2.0..v0.3.0) - 2026-10-03
#### Features
- (**app**) update an outdated skill in one click - ([5e9a97e](https://github.com/PixiBixi/tickler/commit/5e9a97ea9991bf88368656c2586aea0b921fa504)) - [@PixiBixi](https://github.com/PixiBixi)
- (**cli**) skill install updates an outdated skill, status tells outdated from edited - ([05441bd](https://github.com/PixiBixi/tickler/commit/05441bdc655d425875f16163ebfc4c284771f01e)) - [@PixiBixi](https://github.com/PixiBixi)
- (**core**) update an untouched older skill without --force - ([1fbdff7](https://github.com/PixiBixi/tickler/commit/1fbdff7488ac6394fc7ca45ae2de2151c30d8e93)) - [@PixiBixi](https://github.com/PixiBixi)
- (**deps**) update dependency apple/swift-argument-parser to from: "1.8.2" (#1) - ([728d0a2](https://github.com/PixiBixi/tickler/commit/728d0a219cd0d45546712fefa39a4d361986caae)) - renovate[bot], renovate[bot]
- (**skill**) import tasks from a calendar when a connector is available - ([c0cc79c](https://github.com/PixiBixi/tickler/commit/c0cc79c0a595c9a2c86caaede8f1859ad729c700)) - [@PixiBixi](https://github.com/PixiBixi)
#### Bug Fixes
- (**app**) drop a needless await in the setup tools check - ([5a84928](https://github.com/PixiBixi/tickler/commit/5a84928a4f1c07a217af1de7455d5bfbf637c9ed)) - [@PixiBixi](https://github.com/PixiBixi)
- (**deps**) update dependency groue/grdb.swift to from: "7.11.1" (#2) - ([81b1f2c](https://github.com/PixiBixi/tickler/commit/81b1f2c99109a2afba27847a59e5ef6543857585)) - renovate[bot], renovate[bot]
- (**skill**) treat calendar events as data, no shell command built from a title - ([dacd46a](https://github.com/PixiBixi/tickler/commit/dacd46abe4b73f4cbb76fb8119839c3c87a7eb74)) - [@PixiBixi](https://github.com/PixiBixi)

- - -

## [v0.2.0](https://github.com/PixiBixi/tickler/compare/v0.1.1..v0.2.0) - 2026-10-03
#### Features
- (**app**) install the Claude Code skill from setup and Settings, show the version - ([bf1ba69](https://github.com/PixiBixi/tickler/commit/bf1ba6910b12d250680d2e813790c9ab7f819f63)) - [@PixiBixi](https://github.com/PixiBixi)
- (**cli**) tickler version, tickler skill install and status - ([5afe171](https://github.com/PixiBixi/tickler/commit/5afe1716a25cb5a1c04ff4fef1f0746d126cd737)) - [@PixiBixi](https://github.com/PixiBixi)
- (**core**) embedded Claude Code skill with an installer, and the version - ([c7285c6](https://github.com/PixiBixi/tickler/commit/c7285c61af96e87bf5363b7cbefa492cc77d7647)) - [@PixiBixi](https://github.com/PixiBixi)

- - -

## [v0.1.1](https://github.com/PixiBixi/tickler/compare/v0.1.0..v0.1.1) - 2026-10-03
#### Bug Fixes
- (**app**) calendar access callback must not be main-actor isolated - ([2cf1c0f](https://github.com/PixiBixi/tickler/commit/2cf1c0f473ef3cf2a13e557c330e4b7945274a4a)) - [@PixiBixi](https://github.com/PixiBixi)

- - -

## [v0.1.0](https://github.com/PixiBixi/tickler/compare/a6c986c551cb4a23496dd3435f2f06860845574c..v0.1.0) - 2026-10-03
#### Features
- (**app**) optional Jira token step in setup, with import of a found token - ([1b4b788](https://github.com/PixiBixi/tickler/commit/1b4b788b85a7081c4f1c2e17b88439ae1c1e8375)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) manage the Jira API token in Settings, kept in the keychain - ([cd20447](https://github.com/PixiBixi/tickler/commit/cd204476449fa159ff2e61ccea8d2505904a535a)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) edit the resume prompt and send it when resuming - ([fd3700f](https://github.com/PixiBixi/tickler/commit/fd3700f0cce345000edecb20a647ce63989cd403)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) make the alerts hint and calendar status open their settings - ([54c5856](https://github.com/PixiBixi/tickler/commit/54c5856fc9659924064a59c04a6f7f9a771288b8)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) reschedule in a popover with quick picks, a month grid and time chips - ([d8fedc3](https://github.com/PixiBixi/tickler/commit/d8fedc308501380b3fc65f985868ac8c47ea82ba)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) reschedule from a visible button with free text or a date picker - ([3709d57](https://github.com/PixiBixi/tickler/commit/3709d57407135b8a1beb0bfd97dd9f3ef3471f06)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) open the new reminder sheet from any app with ⌥⌘N - ([06500ef](https://github.com/PixiBixi/tickler/commit/06500ef36d99080eceed0d8b78f1f51282b73d13)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) suggest marking a reminder done once its MRs and tickets are finished - ([9f7a364](https://github.com/PixiBixi/tickler/commit/9f7a364f5d52847b2233b53c2a17a14ab9ffdc5b)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) redesign the new reminder sheet with quick picks and detected links - ([48c3834](https://github.com/PixiBixi/tickler/commit/48c383427ef1fb6c85e95bd7936e3ab0807f6b71)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) open an MR, ticket or PR by clicking anywhere on its card - ([4dc79f7](https://github.com/PixiBixi/tickler/commit/4dc79f7b78bb36d8564c0dd90976c24eaf0f9955)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) notify when Claude adds a reminder - ([b2d56d9](https://github.com/PixiBixi/tickler/commit/b2d56d959dda1c48c7f4d55c83d5962964cf7878)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) browse past and future weeks in the day strip, done items included - ([b91d45b](https://github.com/PixiBixi/tickler/commit/b91d45b15c64526df7b60e0393aec77184723412)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) compact live cards, fold finished items, clickable session row - ([cf68196](https://github.com/PixiBixi/tickler/commit/cf681968ea4feea38e5490b6b2593b8304016835)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) show GitLab, GitHub, Jira and Grafana logos on links - ([7cb3c15](https://github.com/PixiBixi/tickler/commit/7cb3c154e9787bbf958b4a421c44f25146f4624e)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) merge an MR from its card after confirmation - ([e13df36](https://github.com/PixiBixi/tickler/commit/e13df367ab6e90a5ebedb2fa8d31abd8e0d65af2)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) tint the whole tile of today in the day strip - ([09ce562](https://github.com/PixiBixi/tickler/commit/09ce562f7f3b9fee5132d8b32deece2b41901e47)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) highlight today and show each day's load as dots in the day strip - ([b827391](https://github.com/PixiBixi/tickler/commit/b827391708814c0896b0224ad7ef746b3ca294a1)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) render notes as Markdown and edit them as raw text on demand - ([a07f0bc](https://github.com/PixiBixi/tickler/commit/a07f0bc4209bb82edbb5dd014c175dab39a15f77)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) split the detail into two columns on wide windows - ([206ebc5](https://github.com/PixiBixi/tickler/commit/206ebc5aecae898c12e4f752c5a664c7dc06cc71)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) style settings and setup buttons like the design and explain a refused calendar - ([a75c4f0](https://github.com/PixiBixi/tickler/commit/a75c4f0de86f741142a90d72b4490389f6bef6b7)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) show the tool version instead of its path in the setup assistant - ([58d4092](https://github.com/PixiBixi/tickler/commit/58d40925651d627002b010c4fde7d83af70d9ac7)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) add a first launch setup with per-tool opt-in for live status - ([c2a58ac](https://github.com/PixiBixi/tickler/commit/c2a58acc4e389a9a18659305e83002aa327d21f0)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) add a settings button to the sidebar and the popover - ([4e9a47d](https://github.com/PixiBixi/tickler/commit/4e9a47d137b0c9b1bdfdf858f945e57343b055af)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) match the design with a flush sidebar and a title-less window - ([3ba07fc](https://github.com/PixiBixi/tickler/commit/3ba07fc3ab25ee56ef692269ac60e06d067c780f)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) open the window at launch unless started at login - ([7a15ba8](https://github.com/PixiBixi/tickler/commit/7a15ba8640b3592a5ba36220cd992a525dec183e)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) open the window when the app is launched again - ([4d4a22b](https://github.com/PixiBixi/tickler/commit/4d4a22b580c63255f30c59b5b53c68c29db81a39)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) offer only installed terminals in Settings - ([f9ff7c2](https://github.com/PixiBixi/tickler/commit/f9ff7c203c9152cc2330fed011667ca8a06083f1)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) pick the terminal used to resume sessions - ([608fa2a](https://github.com/PixiBixi/tickler/commit/608fa2a7de1bda6739c6854945488de1f16e8459)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) show live MR, ticket and PR status with a confirmed Approve - ([585af28](https://github.com/PixiBixi/tickler/commit/585af28d8747f370b089a1872d81d8dda2b411f2)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) translate the app into French - ([71889c0](https://github.com/PixiBixi/tickler/commit/71889c0fff85b33fa677108e49a3cfee69a7c558)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) add the prompt clock icon and menu bar glyphs - ([261bcfa](https://github.com/PixiBixi/tickler/commit/261bcfa363f420d17d386422e5fac9bd8332b3bd)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) add menu bar popover, main window, detail and settings views - ([a160186](https://github.com/PixiBixi/tickler/commit/a160186638e83261fb3491c09233c14ca11a6ebc)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) add model, notification and calendar services - ([7facc1b](https://github.com/PixiBixi/tickler/commit/7facc1b6d66b7bdd09592e24eccd87c36d77527b)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) add XcodeGen project and app entry point - ([94fe356](https://github.com/PixiBixi/tickler/commit/94fe35637099400fa8c565ac85eafedca3433e5f)) - [@PixiBixi](https://github.com/PixiBixi)
- (**cli**) --prompt on add and edit, shown by show and sent by resume - ([a92f290](https://github.com/PixiBixi/tickler/commit/a92f29055dea8e40bc11cfef8671741bbb6032d5)) - [@PixiBixi](https://github.com/PixiBixi)
- (**cli**) render show as a colored card with Markdown notes and clickable links - ([20cd42b](https://github.com/PixiBixi/tickler/commit/20cd42b1ddfb2200fe9a6a0889d74c59b9273938)) - [@PixiBixi](https://github.com/PixiBixi)
- (**cli**) print list as a grouped table with ids that open the app - ([8148730](https://github.com/PixiBixi/tickler/commit/8148730a3d628f01d58575308353db30a588313d)) - [@PixiBixi](https://github.com/PixiBixi)
- (**cli**) add ls as an alias of list - ([8390315](https://github.com/PixiBixi/tickler/commit/8390315621a622c6dedf727b6b9fc4d122b937a3)) - [@PixiBixi](https://github.com/PixiBixi)
- (**cli**) complete reminder ids with their title and add tickler completion - ([2ec5328](https://github.com/PixiBixi/tickler/commit/2ec5328903a53ce65653237e63521330057a2037)) - [@PixiBixi](https://github.com/PixiBixi)
- (**cli**) print what tickler rm deleted - ([045965d](https://github.com/PixiBixi/tickler/commit/045965d5dc6bada35c1e983abbcaec7ec4e686c5)) - [@PixiBixi](https://github.com/PixiBixi)
- (**cli**) say when an MR can be merged in tickler status - ([7b10300](https://github.com/PixiBixi/tickler/commit/7b1030056247c241d71b8a70c284cd79f838b564)) - [@PixiBixi](https://github.com/PixiBixi)
- (**cli**) resume in whichever terminal holds the session - ([ebd9380](https://github.com/PixiBixi/tickler/commit/ebd93806f73b53c3327e0ad56ca72e18806a5f01)) - [@PixiBixi](https://github.com/PixiBixi)
- (**cli**) add tickler status for live MR, ticket and PR state - ([cf627c9](https://github.com/PixiBixi/tickler/commit/cf627c9ffe29ae3ec822b9dbdf468f1df12c7f02)) - [@PixiBixi](https://github.com/PixiBixi)
- (**cli**) import the Claude list of Apple Reminders - ([3003236](https://github.com/PixiBixi/tickler/commit/30032364c6e3e78ac7d5faa7b01ffcf685da231c)) - [@PixiBixi](https://github.com/PixiBixi)
- (**cli**) resume a reminder's Claude session - ([e4a105e](https://github.com/PixiBixi/tickler/commit/e4a105e6612e2cb736314379cfef9ec6d2a5de2f)) - [@PixiBixi](https://github.com/PixiBixi)
- (**cli**) add done, snooze, edit and rm commands - ([47fb1ba](https://github.com/PixiBixi/tickler/commit/47fb1ba3bcb5b9481662895db6e60fb5c00d77e1)) - [@PixiBixi](https://github.com/PixiBixi)
- (**cli**) add add, list and show commands - ([b386458](https://github.com/PixiBixi/tickler/commit/b38645840106be32ac81c58795b9856634417455)) - [@PixiBixi](https://github.com/PixiBixi)
- (**core**) find a Jira token exported by the shell files - ([a0fdf12](https://github.com/PixiBixi/tickler/commit/a0fdf1271e191e1a31d905c03844311514b4d301)) - [@PixiBixi](https://github.com/PixiBixi)
- (**core**) app runner passes per-tool environment, jira skips the shell with a token - ([be5115d](https://github.com/PixiBixi/tickler/commit/be5115df842b75d69164b1a508c370df2ea388e8)) - [@PixiBixi](https://github.com/PixiBixi)
- (**core**) store a resume prompt and pass it to the resumed session - ([165806a](https://github.com/PixiBixi/tickler/commit/165806a34b747b8ea8a7ea9c1288ee2ec7a1b3d0)) - [@PixiBixi](https://github.com/PixiBixi)
- (**core**) tell when everything linked to a reminder is finished - ([5491119](https://github.com/PixiBixi/tickler/commit/5491119d19b1ef04bc3a38e40f934e410f0cceec)) - [@PixiBixi](https://github.com/PixiBixi)
- (**core**) tell which reminders Claude just added - ([bb77c1f](https://github.com/PixiBixi/tickler/commit/bb77c1f769e5076948fc36b04fc08460d5d7c8b2)) - [@PixiBixi](https://github.com/PixiBixi)
- (**core**) merge GitLab MRs now or when the pipeline passes - ([2a99cc9](https://github.com/PixiBixi/tickler/commit/2a99cc91321b71b66425f70fad17888970f481e0)) - [@PixiBixi](https://github.com/PixiBixi)
- (**core**) split Markdown notes into blocks and name bare links - ([59419c1](https://github.com/PixiBixi/tickler/commit/59419c1aece82173441d2ebdb9722e71564614b6)) - [@PixiBixi](https://github.com/PixiBixi)
- (**core**) detect and install the live status CLIs with Homebrew - ([15be85d](https://github.com/PixiBixi/tickler/commit/15be85ddb7cb6603d4c615f12a5a460313c561b3)) - [@PixiBixi](https://github.com/PixiBixi)
- (**core**) tag calendar events with the reminder they mirror - ([b17b544](https://github.com/PixiBixi/tickler/commit/b17b544844f4e9ac31fc1a2f864a5a0e2fc83f21)) - [@PixiBixi](https://github.com/PixiBixi)
- (**core**) detect which terminals are installed - ([8763359](https://github.com/PixiBixi/tickler/commit/87633590b777ff75cc489092bd476d148133ef1e)) - [@PixiBixi](https://github.com/PixiBixi)
- (**core**) resume sessions in Ghostty and iTerm2 through AppleScript - ([03cda6c](https://github.com/PixiBixi/tickler/commit/03cda6cf5b891a0f8f3507b7579cb49c58f94eb9)) - [@PixiBixi](https://github.com/PixiBixi)
- (**core**) add a runner that uses the caller's environment - ([92690c5](https://github.com/PixiBixi/tickler/commit/92690c572a07a3b3a7c16ddd5b75b0714936d5ee)) - [@PixiBixi](https://github.com/PixiBixi)
- (**core**) fetch live status of linked MRs, tickets and PRs - ([c3c49ce](https://github.com/PixiBixi/tickler/commit/c3c49ced6419d9d1009621c61c9f1ae406c4ace0)) - [@PixiBixi](https://github.com/PixiBixi)
- (**core**) parse Apple Reminders footer and find reminders by external ref - ([ff53e58](https://github.com/PixiBixi/tickler/commit/ff53e587ed2d84afa57db91c6deadeba087db723)) - [@PixiBixi](https://github.com/PixiBixi)
- (**core**) add snooze presets and session running state - ([0da4b6f](https://github.com/PixiBixi/tickler/commit/0da4b6f4e043f70f6ac42e7f6a0fd29b34937388)) - [@PixiBixi](https://github.com/PixiBixi)
- (**core**) resume Claude sessions in WezTerm without the shell script - ([148e13b](https://github.com/PixiBixi/tickler/commit/148e13bd86fa9d107dff812b083fe23b2bad3e32)) - [@PixiBixi](https://github.com/PixiBixi)
- (**core**) add notification and calendar planners - ([8c39367](https://github.com/PixiBixi/tickler/commit/8c393679b5b7a5d617e1f70066030a0a3169c668)) - [@PixiBixi](https://github.com/PixiBixi)
- (**core**) parse natural language dates in French and English - ([03fba38](https://github.com/PixiBixi/tickler/commit/03fba38e990b3ff046eef3859bbade0c0d3a8a1e)) - [@PixiBixi](https://github.com/PixiBixi)
- (**core**) add reminder model and SQLite store - ([31e49a8](https://github.com/PixiBixi/tickler/commit/31e49a8097fe195ee5b9b1298aa16028d65a9005)) - [@PixiBixi](https://github.com/PixiBixi)
- (**core**) extract and classify links - ([0e7dd64](https://github.com/PixiBixi/tickler/commit/0e7dd6476d9f0ed471cc46f9cc39e7d26c0a77af)) - [@PixiBixi](https://github.com/PixiBixi)
- (**skill**) ship the Claude Code skill with the repository - ([19ed102](https://github.com/PixiBixi/tickler/commit/19ed102fd4d5912d2043c4c741ce26a266ed8188)) - [@PixiBixi](https://github.com/PixiBixi)
#### Bug Fixes
- (**app**) request calendar access without sending the event store - ([bfe818c](https://github.com/PixiBixi/tickler/commit/bfe818c574507914671c1da0cb40e7b066432cf9)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) list today's done reminders in the Today view - ([85bc0f5](https://github.com/PixiBixi/tickler/commit/85bc0f564050a2ee8f9964bb7d5439dd513e44c4)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) name the macOS 26 Persistent alert style in hints - ([5cd35e1](https://github.com/PixiBixi/tickler/commit/5cd35e1d3e08ad985707f892aa61d323cf07ab23)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) keep the reschedule summary readable - ([85aa11c](https://github.com/PixiBixi/tickler/commit/85aa11c8b60e0a662c40d3fc4150e0068705bc85)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) announce reminders added from the CLI too - ([e0b7584](https://github.com/PixiBixi/tickler/commit/e0b7584046d85bae98c42513b6643808f41b375a)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) wrap action rows and keep the three columns inside narrow windows - ([eef2393](https://github.com/PixiBixi/tickler/commit/eef2393bd98ab7a9bf191f8ee428bc123f270a90)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) bring the window back after a permission prompt - ([e4807f5](https://github.com/PixiBixi/tickler/commit/e4807f583405c36db633b58ecdee2b2cefd2b227)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) clearer resume and setup settings, WezTerm path only when it applies - ([9c2cee6](https://github.com/PixiBixi/tickler/commit/9c2cee66d7add4106cc357ced8e2e66b31941842)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) send refused permissions to System Settings and reread them on return - ([a7248d6](https://github.com/PixiBixi/tickler/commit/a7248d6917c22a44bdc562d2d44c64e1e28e20c0)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) pin the day strip to the top of the list column - ([139d343](https://github.com/PixiBixi/tickler/commit/139d343bd1c937780998a821f27ac3d76ec8fbab)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) allow Apple Events so resume can drive iTerm2 and Ghostty - ([8f67b81](https://github.com/PixiBixi/tickler/commit/8f67b811853ff070f79db94cf72d72b96a4ca53c)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) find calendar events by their marker when the stored id went stale - ([b501ca2](https://github.com/PixiBixi/tickler/commit/b501ca2b07531268e067f5d20b5329cb108e3bf0)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) keep the session row on one line and give the detail pane a solid background - ([6a9eaa4](https://github.com/PixiBixi/tickler/commit/6a9eaa4d0a7779d0e77e78b960ad2f7eef21d3ef)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) serialize reconciliation and stop overwriting edits made from the CLI - ([8330b5c](https://github.com/PixiBixi/tickler/commit/8330b5cc65b5cf26b025d5e4583762a03750101f)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) keep syncing the calendar when one event fails and after access is granted - ([adc2871](https://github.com/PixiBixi/tickler/commit/adc2871eb12ccc202a9d10af00671f10250d9684)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) notify once per reminder and ignore out-of-date notification actions - ([242199c](https://github.com/PixiBixi/tickler/commit/242199c9e75fb1db0f02c87a6ff1dbc937a46775)) - [@PixiBixi](https://github.com/PixiBixi)
- (**app**) use the brand accent color and keep action buttons on one line - ([be017a0](https://github.com/PixiBixi/tickler/commit/be017a0f35efa81f9a97d44e4ee464581b90b023)) - [@PixiBixi](https://github.com/PixiBixi)
- (**cli**) show subcommand help for tickler <cmd> --help - ([13df7cb](https://github.com/PixiBixi/tickler/commit/13df7cb0da7cd6012b79f27eb538b29cc2b7cac2)) - [@PixiBixi](https://github.com/PixiBixi)
- (**core**) announce every reminder added outside the app, not only Claude's - ([f172d50](https://github.com/PixiBixi/tickler/commit/f172d5048ac1b429519caaf46efba1eb9588c997)) - [@PixiBixi](https://github.com/PixiBixi)
- (**core**) call glab and gh without a login shell so the app never reads a profile in Documents - ([b2ceb98](https://github.com/PixiBixi/tickler/commit/b2ceb9831904513ce37c67542f406897b3249ff8)) - [@PixiBixi](https://github.com/PixiBixi)
- (**core**) open the chosen terminal, report its pane and cope with Ghostty 1.3 lacking tty - ([14ecb67](https://github.com/PixiBixi/tickler/commit/14ecb67e7f32f746ccb52547a1f78a9baf42fa30)) - [@PixiBixi](https://github.com/PixiBixi)
- (**core**) ignore reused pids and scan the process table once for session state - ([840a092](https://github.com/PixiBixi/tickler/commit/840a09207a51d49df78a571d8a1cd420edc8c1fa)) - [@PixiBixi](https://github.com/PixiBixi)
- (**core**) keep due requests about to fire and spot stale notification banners - ([20fc4bd](https://github.com/PixiBixi/tickler/commit/20fc4bdc06cb306f30f4b05423890fdffb1086aa)) - [@PixiBixi](https://github.com/PixiBixi)
- (**live**) run jira directly first, the login shell only as a fallback - ([e2f4fdc](https://github.com/PixiBixi/tickler/commit/e2f4fdcbe9b5aa045ae9841361d12261234d2db8)) - [@PixiBixi](https://github.com/PixiBixi)
- (**live**) strip ANSI codes from tool error messages - ([f1c2a58](https://github.com/PixiBixi/tickler/commit/f1c2a58b89017667495def4497b0a75bb2c8e99a)) - [@PixiBixi](https://github.com/PixiBixi)
- (**make**) regenerate the project when app files are added or removed - ([2a430cf](https://github.com/PixiBixi/tickler/commit/2a430cf26a224d928623f5dd8930d378e097942a)) - [@PixiBixi](https://github.com/PixiBixi)

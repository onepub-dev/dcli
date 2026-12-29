# 10.4.12

- Ship DCli 10.4.12 with multibyte line reading, menu selection,
  sorting and file-handle fixes.

# 10.4.11

- Ship DCli 10.4.11 with reviewed Ask, terminal, protected-file restoration
  and permission-preserving replacement fixes.

# 10.4.10

- Ship DCli 10.4.10 with corrected NamedLock release and Windows contention handling.

# 10.4.9

- Ship DCli 10.4.9 with corrected command quoting, glob filtering and faster parsing.

# 10.4.8

- Use DCli 10.4.8 for background warmup and Windows process argument handling.

# 10.4.7

- Ship the failed-warmup compile fix with matching generated version metadata.

# 10.4.6

- Return a nonzero exit code when compile warmup fails, without reporting or installing an executable.

# 10.4.5

- Run `dcli compile --system` as the normal user and elevate only a compiled installer, avoiding Dart and Flutter startup under sudo.
- Document the normal-user command and test that the installer compiles.

# 10.4.4

- Add `dcli compile --system` to install compiled scripts or package executables for every user.
- Compile as the invoking user, then install executables and native bundles with elevated privileges.

# 10.4.3

- Include DCLI 10.4.3's native permission checks in the command executables.

# 10.4.2

- Require the patched `dcli` release and keep installer activation versions aligned.

# 10.4.0

- Upgrade dependencies and raise the minimum Dart SDK to 3.10.1.
- Repack project templates for DCli 10.4.0 and rebuild the command executables.

# 10.3.0

- Add `dcli compile --packed` to distribute the compiled application and native
  libraries as one compressed, self-extracting executable. Keep the existing
  hidden bundle mode by default. Cache extraction is serialized, verifies files,
  and repairs missing or corrupted contents.
- Split `dcli pack` resources across independently gzip-compressed 256 KiB part
  classes. Packing and extraction process parts serially with bounded buffers.
  Existing generated resources remain readable; new resources require the
  updated library and use `unpack()` rather than the legacy `content` getter.
- Make the pack command select the working project when invoked from source.
- Report final launcher, executable, bundle, and library paths after compilation
  and installation, suppressing temporary compiler output paths.

# 10.2.0

- `dcli compile` now detects native build hooks and packages native libraries in
  a hidden `.name.bundle/` directory beside a native executable launcher. Run
  `./name` as usual, including for scripts in the project root; no parent `lib/`
  directory is created.
- `--install` and `--package` install the launcher and its private bundle together.
  Distribute both parts together. Scripts without bundled native libraries
  continue to produce standalone executables.

# 10.1.0
- Upgrade pubspec_manager to 4.0.0
- Add GitHub Actions workflow to publish DCli


# 10.0.0
- fixed completion test.
- fixed a time out in the compile test.
- fixed lints after upgrade lint_hard.
- we now restore the XDG_RUNTIME_DIR and DBUS_SESSION_BUS_ADDRESS env vars on linux when releasing sudo priviledges.
- Upraded dependencies: lint_hard, cixrcular_buffer. Modifed stacktrace to stackTrace in dcli exception dervived exceptions for consistency.


# 9.0.2
- added the observe() method to NamedLock so you can see if a lock is being held and by who.


# 9.0.0
- Removed deprecated public APIs and deprecated entry-point libraries.
- Raised Dart SDK lower bounds where required by dependency upgrades.
- Upgraded win32 to 6.0.1 and dart_console to 5.x.
- Removed the dcli_common publish_to override so packages publish to pub.dev.

# 8.4.2
- preping the 8.4.2 release.
- removed the publish_to which was pushing it to onepub.
- excluded logs.
- unused.
- restored overrides paths to relative
- Fixed a bug in read that was mixing codecs.
- updated templates to use latest version of dcli.
- templates changed to use dcli rather than dart for #!
- reverted the test scripts using #! dcli as it affects the output that the tests rely on.
- replaced #! dart with dcli to take advantage of the faster startup.


# 8.4.1
- Change the script runner to use the --resident flag to improve startup times for dart scripts (from 5sec down to 1).  
- Fixed a bug where the -v flag wasn't actually enabling verbose logging.
- moved flag class into its own file, verbose and help as well.



# 8.4.0
- no using the  document_throws package to document all exceptions.
- document all exceptions.
- cleaned up  some of the hand documented exceptions to fully utilise the @Throwing lints.
- fixed formatting.
- Added option includeParentEnvironment to start methods to resolve https://github.com/onepub-dev/dcli/issues/263.


# 8.3.0
  - DCLi functions which execute process have assumed that data is ascii which is incorrect as most cli system utilise utf-8.
  This updates changes the default encoding to utf-8 and provides the ability to select the encoding.
  These changes should be backward compatible whilst fixing the output of programs that output mulit-byte utf-8 data.
  Functions like `start()` now take an 'encoding' parameter which is used if no Progress is passed to the method. If you pass in 
  a Progress then the encoding of that Progress is used.
  - Added encoding-aware Progress classes.

# 8.1.0
- upgraded to lint_hard 6 and applied fixes.
- Improvements to the dcli lock command, it now creates a restore file with a list of the original deps. It no longer locks transient dependencies - ths may be a bad idea but currently the pub lish command enforces a max of 100 direct dependencies so locking transient dependencies is an issue (as they need to be brought into the pubspec.yaml). Implemented the dcli 'unlock' command which restores the pubspec.yaml to its original state.

# 8.0.0
- retracted 7.2 as it had a breaking api change (setVerbose is no sync).
- This is a re-release of 7.2 with the correct version number reflecting
that breaking change.

# 7.2.0
- Fixes #260 - thanks to @passy for the suggested fix.
- moved exitCode read into a finally block to guarentee that we read the exit code as we have seen child processes go into a defunct state due the parent not reading the exit code.
- terminal is no longer a required arg, it sets to false by default.
- reverted the use of TokenEvaluation from win32 as not all 5.x version of win32 have the replacement TokenEvaluation.
- Fixed a bug in the RunnableProcess.run method which was failing to throw a RunException if the exit code was  non-zero and nothrow was false.
- upgraded to lint_hard 6.x

# 7.1.0
- part of synchronous release with dcli.

# 7.0.2
- updated to code to conform to the lates lint_hard lints. Work on the 'pack' command to ensure it generates code that conforms with the latest lint rules.
- changed the ask call to readlineSync to use the newer utf8 global var.


# 7.0.0
- BREAKING: copyTree now copies empty directories and symlinks. To get the original behaviour pass in 'includeEmpty: false' and 'includeLinks: false'.
- deprecated symlink in favour of createSymLink

# 6.1.2
- Added new method withPrivilegesAsync
- forced native_synchronisation to 0.7.1
- Fixed bug on windows which resulted in the projectRootPath being /C:/

# 6.1.0
- upgraded to archive 3.6.1 to overcome dart 3.5 compatibility issue. 
- upgraded all packaages to scope 5.x 
- upgraded to native_syncronization_temp 0.7.1 to fix macos and windows compatiability issues.

# 6.0.5
- updated the min constraint to dcli 6.0.5 as I think on systems with an older
version of dcli dcli_sdk was being linked to the older version.

# 6.0.3
- upgraded to archive 3.6.1 to overcome dart 3.5 compatibility issue. upgraded all packaages to scope 5.x upgraded all packages to lint_hard 5.x
- lint fix.

# 6.0.2
- upgraded to native_synchronise_temp 0.5.0 to resolve https://github.com/onepub-dev/dcli/issues/252

# 6.0.0
- Breaking
The AskValidator now takes an additional argument 'customErrorMessage'. This will only affect
users that have built custom ask validators.
change `String validate(String line) ` to `String validate(String line, {String? customErrorMessage})`
  and then return the customErrorMessage rather than you usual error message if the customErrorMessage is not null.
  When outputing an error from you validator you should use `customErrorMessage??'my original error'`
Thanks to Emad Beltaje for the contribution!

- Upgraded to win32 v5 to fix an issue with a deprecated api for dart 3.5.

# 5.0.0
- Breaking
-- Removed a number of the withXX sync functions in favour of withXXAsync
as the sync versions were dangerous as it was too easy to make async 
calls within the callback and then the withXXX method would return
before the callback completed.

We have left stub methods for the old withXXX form that are marked as deprecated and will throw an UnsupportedError if you call them.

-- withTempDir replaced by withTempDirAsync
-- withTempFile replaced by withTempFileAsync
-- withFileProtection replaced by withFileProtectionAsync


- Removed a number of redundant methods from the dcli package that
were just pass throughs to the dcli_core package.  As the dcli barrel
file now exports the dcli_core functions for these methods there should 
be no noticiable difference in the API.

- Added new method PubCache::pathToGlobalPackage

- Fixed a bug in NamedLock which was causing a dead lock if the an existing
lock file was found but the owning process was no longer runnimg.
- upgraded to settings_yaml 8.2.0
- removed the DCLIFunction wrapper for a number of functions as it serves no purpose. 
- removed move_tree as it was just a wrapper for dcli_core method of the same name.
- moved the move and moveDir wrapper functions and exposed the dcli_core versions.
- replaced all occurances of withTempFile with withTempFileAsync
- move to using native_sychronisation_temp until the official release.


# 4.0.3
- fix ProgressMixin.firstLine throwing if there are no lines - contributed by @sstasi95

# 4.0.2
- removed overridden dep.
- Added a sync test for exitCode.
- temporary cleanup of the withLock methods until we get a real fix for the runtime lock package.
- update version.
- turned off debugging, cleaned old code.
- removed old startIsolate and renamed startIsoalte2 to startIsolate.

# 4.0.0
- Merge pull request #246 from tsavo-at-pieces/master
- Added NamedLock.guard to dcli compile commmand
- Update run_specific_unit_tests.yml
- Dedicated workflow for Specific Isolated Testing
- Fail Fast -> False
- Put failing tests at the end
- Bump NamedLocks Package
- Tests Passing
- Reduce Default Lock Name Length
- Refactored NamedLock.withLock
- Update named_lock.dart
- Update to unit_testing_path in CI/CD
- Update run_unit_tests.yml
- Update Full Template to not require flutter
- Update run_unit_tests.yml
- Update run_unit_tests.yml
- Update run_unit_tests.yml
- Update run_unit_tests.yml
- Remove awaits from DartProject.warmup() in dart_test
- Updating Unit Testing in CI
- Isolate Specific Tests
- Updated dart_project.dart
- Testing Named Locks
- Update runtime_named_lock usage
- Initial NamedLocks Sandbox (Unix Only)
- Merge branch 'master' of github.com:onepub-dev/dcli
- updated deps.
- remove pipe tests as we are deprecating it.
- added test for availableSpace
- lint cleanups
- fixed a bug in the windows wmic line parser.
- Merge branch 'master' of https://github.com/onepub-dev/dcli
- fixed regGetExpandedString as it appears that we were passing the wrong flags for the data we were trying to get back.
- removed sink and process as we are replacing these with halfpipe.
- removed pipeTo as we are moving to use halfpipe.
- Merge branch 'master' of github.com:onepub-dev/dcli
- commented out the Pipe class. We are going to replace it with halfpipe.
- Made the ProgressiveLineSplitter public.
- removed waitForStart as its no longer being used.
- add todo re-unused code
- Fixed a bug in DartSdk that was causing it to hang as it was unnecessarily calling processUntilExit.
- updated printerr to take an Object? as does print as it makes it more flexible.
- Fixed a bug in dart_project which resulted in an incorrect path to the project when running in a unit test.
- updated test script beta.4
- fixed the compile test as it wasn't correctly matching the exception.
- removed unused code
- removed redundant code
- corrected the path to the dcli_unit_tester package.
- added catch block into isInstalled so that it would throw if an invalid package name was installed. instead it just returns false.
- grammer
- removed unused method runv2

# 4.0.1-beta.4
- added back in the missing nothrow arg to start method.
- Fixed running of detached processes. We were trying to get the exit code which would never work.
- Added some missing async statements when using named locks. Fixed a bug in dart_project when running in a unit test. It was getting the platformComfig which was a uri of the form file:// but then trying to process it as a simple path.
- moved message_response to its own file. Added a processor for exceptions as we were dumping exceptions generated in the isolate on the ground. Fixed a bug when we call start in with mode terminal. We were still trying to attach to the stdio stream when the don't actually exist. The same goes for detached. added json encoding to DCliException and RunException so we can pass them over the isolate boundary via a mailbox.
- changed namedLock to async until tsavoc has a chance to merge in his sync version.  We may need a sync and async version to
 allow for async callbacks.
 - still no action on async validation methods for 'ask'.

Most unit tests are now working and most of the common process execution paths appear to be working.


# 4.0.1-beta.2
- upgraded to the latest version of dart_console.
- migrated back to dart_console as I'm now the maintainer.
- down graded max win32 version to 5.3 to avoid deprecation notices.
- renabled support for terminal mode on the start command. Still needs more testing.
- minor code refactor.
- Reverted the use of win32  to constansts deprecated from 5.4.0 to improve our compatability window.

# 4.0.1-beta.1
## Breaking
- fetch/fetchMulti are now async.


Still a chunk more to do but the core 'good' paths seem to be mostly working when running processes.
Optimistically this will get most people over the hump whilst we clean up the few remaining problems.

There are still some concerns around running a process in 'terminal' or 'detached' mode and I've not done any testing (and there is a path missing) of
getting stdin attached to the process. This is probably the remaining 'big' issue but I think I can see a path through this.

Take it for a spin and let us know how you go. I will try to priorities the issues that are burning people the most.

# 4.0.1-alpha.11
- merged #234 from tsavo-at-pieces which provides windows support for 
synchronous process calls. Big thanks for the work on this Tsavo!!!
- migrated away from custom implementation of mailboxes to the native_synchronization package. Big thanks to @mraleph for his massive contributions and trial conversion of dcli to dart 3.x which most of my
work is based off.

# 4.0.1-alpha.8
- fixed the sdk range for dcli_common
- switch to activating dcli_sdk instead of dcli.

# 4.0.1-alpha.7
- upgrade settings_yaml version.

# 4.0.1-alpha.6
- failed released - so did it again

# 4.0.1-alpha.5
- upgraded to latest version of pubspec_manager.
- removed conflict for Platform definition.
- Added support ot the Ask function to validate urls.
- Fixed a null check in the new inDocker method.
- updated the DockerShell to use /proc/1/cgroup to determine if we are in a docker container as the test for .dockerenv no longer 


# 1.0.0
- ignored .failed_tracker
- dry run of dcli_sdk release.
- moved buid_templates in the dcli_sdk package as that is where they are now used.
- created a basic readme for the dcli_sdk package.
- Fixed up classes names from the pubspec_manager package as they had changed.
- removed a binary
- updated package deps
- added required repository statement.
- updated the description.

# 4.0.1-alpha.6
- removed a binary
- updated package deps
- added required repository statement.
- updated the description.

# 4.0.1-alpha.3
- Fixed the move function as well. It now also falls back to copy/delete on any error.
- added new projects to the replease process.

# Atlantis profile directories

Launch the executable directly to opt in to a separate Atlantis profile.

```sh
/path/to/Atlantis.app/Contents/MacOS/Atlantis --profile-directory /path/to/profile
```

Startup creates the profile and its `worlds` and `Logs` directories and reports
the effective storage directory and preference suite on the process log.
The suite name derives from the canonical path. Reopening that path reuses
the suite. macOS stores suite preferences separately from the profile's
archive files. Moving the directory changes the suite identity.

During startup, Atlantis loads valid world archives and shows an OK-only
dialog with the path of each rejected `.awd` file. The rejected files
stay on disk. If no worlds load, Atlantis displays its built-in worlds.

Atlantis-owned preferences, worlds, hotkeys, toolbar events, globals,
and the default log directory use the selected profile. In **Open
Specific Logfile**, a relative path such as `MUD/session.txt` resolves
under the profile's `Logs` directory. Use an absolute path or a
home-relative path beginning with `~/` to choose another location.
The **Save Log** dialog also accepts destinations outside the profile.
Without the profile flag, relative log paths use `~/Documents` and
Atlantis uses its normal defaults and Application Support directory.

Lemuria and AppKit continue using the application preference domain for
framework settings such as window grouping and view state. The Preferences
window disables frame autosave in profile mode. The hosted smoke runner stages a separate app
identity in the current user context, so framework settings use a
disposable application domain. Atlantis refuses to host tests without a
profile or equivalent isolation. See [Testing Atlantis](Testing.md#running).

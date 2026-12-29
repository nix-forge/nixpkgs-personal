# Quiet Indicator

macOS 27 shows a Live Activity while an application uses accessibility access.
Quiet Indicator hides it for a list of trusted applications and leaves it in
place for every other application. It has no window and no menu.

It needs macOS 27.3 or newer and an administrator account, because
`log stream` is limited to administrators.

## Use

```sh
quiet-indicator --run --trust com.example.WindowManager com.example.Dictation
```

Run this from a launch agent. The executable is inside
`Quiet Indicator.app/Contents/MacOS`. It accepts these arguments:

| Arguments | Effect |
| --- | --- |
| none | Ask for access to the two preference locations, then exit |
| `--run --trust ID...` | Hide the indicator for these bundle identifiers until stopped. Ask for access first if it is missing |
| `--check` | Print whether the saved access allows reading, and the current settings |
| `--restore` | Show the indicator again for the applications that this app hid |

The launch agent asks for access when it starts without it, so there is nothing
to open by hand. macOS requires this consent once and offers no way to declare it
without device management. It can first ask whether Quiet Indicator may access
data from other apps; allow it. Two dialogs follow:

1. The `Preferences` folder in `~/Library/Group Containers/group.com.apple.controlcenter/Library`. The dialog opens inside this folder.
2. The file `~/Library/Preferences/com.apple.universalaccess.plist`. Select it if it is not already selected.

Choose Allow in both. While the indicator is on, macOS replaces the second file
about every ten seconds, which makes an open dialog useless. The app then closes
the dialog and shows a new one.

The app saves the access only if it can then read both files. It cannot check
writing without changing a setting. The agent then exits with an error status, so
that launchd starts it again with access. Its `KeepAlive` must restart it after an
unsuccessful exit.

If you cancel a dialog, the agent exits normally and asks again at its next
start. When macOS rejects a change, it logs a message and also exits normally.
Open the app to grant access again. The agent's `WatchPaths` should name
`~/Library/Preferences/dev.ianmh.QuietIndicator.access.plist`, which each grant
replaces.

## How it works

System Settings has a switch for each application that hides its Live Activity.
Quiet Indicator turns it off for the trusted applications through the same system
function. When every application in use is hidden, macOS shows a menu bar icon
instead. Quiet Indicator withdraws that icon through Control Center's list of
allowed menu bar applications.

The menu bar ignores a disallowed entry when it creates an icon, and only
reacts to a later change from allowed to disallowed. The app therefore follows
the log messages of the two system agents, makes that change after the icon
appears, and allows the entry again as soon as the icon is gone.

The menu bar stops following its settings when `cfprefsd` restarts, and only a
new menu bar process follows them again. If the menu bar does not log a saved
change, the app restarts it once and logs that. The menu bar disappears for about
a second. The app does not repeat this until the menu bar has logged a change.

The icon stays visible in all of these cases:

- An untrusted application is in the hidden list. This applies even while that
  application is not running.
- macOS shows the icon for another reason, or its log messages are not
  understood.
- Two attempts to withdraw the icon failed. The next new icon is tried again.

Applications are matched by bundle identifier only. macOS does not check their
signatures here.

## Undo

Undo the changes while the app is still installed. Stop the launch agent first,
because an agent that is still starting could hide the applications again after
the undo:

```sh
launchctl bootout --wait gui/$(id -u)/org.nix-community.home.quiet-indicator
open -n -a "Quiet Indicator" --args --restore
```

This shows the applications that Quiet Indicator hid. Applications that you hid
yourself stay hidden. The app forgets its record of these entries only after
macOS confirms the change, so a failed attempt can be repeated. Check the result
in the log:

```sh
/usr/bin/log show --last 5m --predicate 'subsystem == "dev.ianmh.QuietIndicator"'
```

After the log confirms the result, remove the agent and the app before the next
login, which would start the agent again.

If the app is removed without this step, the trusted applications stay hidden
and macOS shows its fallback icon for them.

## Limits

- The Live Activity can appear for about a second when the agent starts.
- The icon can be visible for a moment after it is created.
- If a start is interrupted and you then switch on an application that you had
  hidden yourself, the app can mistake that for its own unfinished change. Undo
  can then hide the application again.
- A normal exit allows the icon again. After a crash or power loss while the icon
  is withdrawn, the entry stays disallowed until the agent starts again.
- Control Center's list has no atomic update. The app reads it right before each
  write, but a change that another process makes within those milliseconds can
  be lost.
- If the menu bar stops following its settings again before it has confirmed the
  restart, the icon can stay in the wrong state until the next change.
- If the system drops a log message, the icon can stay in the wrong state until
  the next change, for example when the screen locks.
- The log messages, the preference layouts and the system function are not public
  interfaces. Check them after each macOS update.

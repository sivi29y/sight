# Contributing to Sight

Bug reports, fixes and forks are all welcome. Sight is MIT-licensed, so you can also take it and make it your own.

## Reporting a bug

Open an issue with your system and version, what you expected, and what happened. For a break that came at the wrong time (or didn't come), a few lines of the debug log help a lot: see "Debug log" in the [README](README.md) for the Mac, and `SIGHT_DEBUG=1 sight` for Linux. Remove anything private first: the Linux log includes window titles.

## Changing the code

The timer rules live apart from the system code, so most of them can be tested on any computer:

| Rules | Used by | Run the tests |
|---|---|---|
| `Sources/SightCore` (Swift) | Mac, iPhone, Watch | `swift test` |
| `windows/SightCore` (C#) | Windows, Linux | `dotnet test windows/SightCore.Tests` |
| `android/app/.../core` (Kotlin) | Android | `cd android && ./gradlew testDebugUnitTest` |

- The three copies follow the same rules. If you change how breaks are counted in one, please change the others too, or say in the pull request that they still need it.
- Add a test when you change a rule.
- Keep it small: no new libraries unless there's no simple way around it, and nothing that sends data anywhere.

The README has build steps for each app. GitHub runs all three test suites and builds the Mac, Windows, Linux and Android apps on every pull request. It doesn't build the iPhone and Watch apps, so try those in Xcode if you change them or the Swift rules.

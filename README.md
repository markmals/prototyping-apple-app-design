# prototyping-apple-app-design

An agent skill that designs iPhone, iPad, Mac, Apple Watch and Vision Pro apps as throwaway SwiftUI prototypes, in the spirit of Claude Design. The agent asks about the brief, builds screens against mock data, screenshots every screen and state in the Simulator, and revises from what the screenshots show. A build that succeeds proves nothing about a layout, so the skill does not let the agent call a screen done until it has looked at the capture.

## Install

```bash
npx skills add markmals/prototyping-apple-app-design
```

That installs the skill into the current project. Add `-g` to install it for every project. Then ask your agent for a design: "Prototype a reading tracker for iPhone and Mac, and show me two directions for the library screen."

## Requirements

- macOS with Xcode 26 or later
- An iOS 26 or later Simulator runtime
- Screen Recording permission for your terminal, only if you capture Mac windows (`shoot.sh --platform macos`)

## What the agent produces

A prototype is an Xcode project generated from the bundled template. One target builds for iPhone, iPad, Mac and Vision Pro, and `--watch` adds a watchOS target. Source folders are file-system synchronized, so the agent adds screens without touching `project.pbxproj`, and you can keep Xcode open on the same folder and use the canvas while it works.

Inside the project:

- Domain models are plain structs behind one protocol per capability. A mock backend implements the protocol from realistic fixtures, and no view names the mock.
- Every data-backed screen is designed in its loading, empty, loaded and failed states.
- Exploratory requests get two to four variants that disagree about something structural, such as navigation model or density, rather than a single pick.
- Captures cover light and dark appearance, accessibility text sizes and real Mac windows.
- `DESIGN-NOTES.md` lists the screens, the design decisions and the protocol a production app replaces the mock with. The screens survive whether production uses SwiftUI, UIKit or AppKit.

## What's in the skill

| Path | Purpose |
| --- | --- |
| `SKILL.md` | The workflow and rules the agent follows |
| `REFERENCE.md` | Opening questions, Liquid Glass APIs, native-design rules, preview conventions, platform notes, the handoff template |
| `scripts/new-prototype.sh` | Creates a prototype project from the template |
| `scripts/shoot.sh` | Builds and captures screens in a simulator of its own, or in a Mac window |
| `scripts/preflight.sh` | Checks that run before a build: invented SF Symbols, type names that shadow SwiftUI, mocks leaking into views, hardcoded colours, unregistered screens |
| `scripts/check-symbols.sh` | The SF Symbol and asset-name part of preflight, on its own |
| `scripts/apple-ref.sh` | Captures Apple's own apps from the Simulator as design references |
| `scripts/contact-sheet.sh` | Tiles a set of captures into one image for comparison |
| `template/` | The Xcode project: gallery, screen catalog, capture harness and a sample notes domain |

## Optional: a local copy of the HIG

The agent reads Apple's Human Interface Guidelines from developer.apple.com unless a mirror is installed next to this skill. The `apple-hig` skill from [mac-dev-skills](https://github.com/proj-theseus/mac-dev-skills) is one:

```bash
npx skills add proj-theseus/mac-dev-skills --skill apple-hig
```

## License

MIT. See [LICENSE](LICENSE).

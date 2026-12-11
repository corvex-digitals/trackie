# iOS "Today" widget

`TrackieWidget.swift` is the iOS counterpart of the Android widget
(`android/app/src/main/kotlin/com/trackie/trackie/TodayWidgetProvider.kt`).
The Dart side (`lib/core/platform/home_widget_sync.dart`) already writes the
data and asks for reloads. Adding a widget target must be done in Xcode, so
this file is not built yet. To add it:

1. Open `ios/Runner.xcworkspace` in Xcode.
2. File → New → Target → **Widget Extension**. Name it `TrackieWidget`,
   untick "Include Configuration App Intent" and "Include Live Activity".
   Let Xcode create the files, then replace its generated Swift file with
   `TrackieWidget.swift` from this folder.
3. Set the extension's deployment target to iOS 17 (for
   `containerBackground`), or remove that modifier for older versions.
4. On **both** the Runner and TrackieWidget targets: Signing & Capabilities
   → + Capability → **App Groups** → add `group.com.trackie.trackie`. If
   you change the group id, change `HomeWidgetSync.iosAppGroup` in Dart
   and `appGroup` in the Swift file too.
5. Make sure the extension's "Embed Foundation Extensions" build phase in
   Runner lists `TrackieWidget.appex` (Xcode adds it), and that the Runner
   target's build phases run "Embed Foundation Extensions" before "Thin
   Binary" if the build complains about a cycle.
6. Register the `trackie` URL scheme on Runner (Info → URL Types) so
   tapping a task opens it.

# Gigxer UI Preview

A standalone iPad preview of Gigxer’s display and fader banks. The screens use
sample mixer state. Audio playback and capture, live meters, recording, MIDI,
and WING remotes are unavailable in the preview.

## Build

Open `ipad/GigxerUI.xcodeproj` in Xcode 16.2 or later. Run the **GigxerUI** scheme
on an iPad simulator with iPadOS 16 or later. For a physical iPad, select your
signing team in Xcode. The app appears as **Gigxer Preview** and uses the bundle
identifier `org.sidecar.app.ipad.preview` so it can be installed alongside Gigxer.

## UI state

`MixerView.swift` renders the controls through `MixerModel` in `SidecarApp.swift`.
`MixerBridge.mm` provides the preview's in-memory data. The model is the point
where a future PakPak connection can read and send control changes.

## Source and license

Gigxer adapts [Audbol’s Sidecar](https://github.com/Audbol/Live-Daw) and the
[Live-Daw fork](https://github.com/arregloskati-hash/Live-Daw) at base revision
`445d3f8b8d031abc8c962ee2a9f928553d0309c4`. Gigxer is distributed under the
[GNU Affero General Public License v3](LICENSE). See the
[third-party notices](THIRD_PARTY_NOTICES.md).

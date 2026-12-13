import SwiftUI

extension Color {
    static let desk = Color(red: 0.035, green: 0.049, blue: 0.073)
    static let deskPanel = Color(red: 0.072, green: 0.089, blue: 0.121)
    static let deskControl = Color(red: 0.115, green: 0.135, blue: 0.176)
    static let deskLine = Color(red: 0.173, green: 0.195, blue: 0.24)
    static let deskText = Color(red: 0.92, green: 0.95, blue: 0.99)
    static let deskDim = Color(red: 0.63, green: 0.68, blue: 0.76)
    static let deskAccent = Color(red: 0.33, green: 0.88, blue: 0.78)
    static let deskSend = Color(red: 0.78, green: 0.68, blue: 1)
    static let deskWarn = Color(red: 1, green: 0.70, blue: 0.39)
    static let deskMute = Color(red: 1, green: 0.44, blue: 0.45)
    static let deskBank = Color(red: 0.98, green: 0.72, blue: 0.40)
    static let deskSelect = Color(red: 0.53, green: 0.87, blue: 0.65)

    private static let channelSwatches: [Color] = ([
        0x637FC8, 0x7774D8, 0xA889E9, 0x59B6BE, 0x64CB91, 0xAFD575,
        0xE8CE7E, 0xBE9578, 0xE56C72, 0xE8999B, 0xE28AB7, 0xCE78BD,
        0xBCB16D, 0x77B3EE, 0xEDAC74, 0x6BCDB7, 0xA7ADBC, 0xC6B5E6
    ] as [UInt32]).map { rgb in
        Color(red: Double((rgb >> 16) & 255) / 255,
              green: Double((rgb >> 8) & 255) / 255,
              blue: Double(rgb & 255) / 255)
    }

    static func channelTint(_ index: Int) -> Color {
        guard index > 0, index <= channelSwatches.count else { return .deskDim }
        return channelSwatches[index - 1]
    }
}

private enum DeskPage: String, Hashable {
    case channel = "Home", effects = "Effects", meters = "Meters", routing = "Routing", audio = "Setup"
    case show = "Library", utility = "Utility", bank = "Bank View", groups = "Groups", record = "Record"
    case transfer = "Channel Transfer"

    static let displayKeys: [Self] = [.channel, .effects, .meters, .routing, .audio, .show, .utility]

    var icon: String {
        switch self {
        case .channel: "slider.horizontal.3"
        case .effects: "waveform.path.badge.plus"
        case .meters: "chart.bar.xaxis"
        case .groups: "square.stack.3d.up"
        case .routing: "arrow.triangle.branch"
        case .show: "folder"
        case .record: "record.circle"
        case .audio: "cable.connector"
        case .utility: "gearshape"
        case .bank: "square.grid.3x2"
        case .transfer: "arrow.left.arrow.right.square"
        }
    }
}

private struct FaderSend: Hashable {
    let source: StripID
    let destination: StripID
}

private enum FaderPanelMetrics {
    static let leftCapacity = 12
    static let centerCapacity = 8
    static let bankGap: CGFloat = 8
    static let railWidth: CGFloat = 52
    static let railGap: CGFloat = 4
    static let bankInset: CGFloat = 1
    static let stripGap: CGFloat = 2
    static let modulePadding: CGFloat = 3
    static let namePlateHeight: CGFloat = 55
    static let minimumStripWidth: CGFloat = 44

    static var railAndInsets: CGFloat { railWidth + railGap + bankInset * 2 }

    static func gaps(for visible: Int) -> CGFloat {
        let intervals = max(0, visible - 1)
        return CGFloat(intervals) * stripGap + CGFloat(intervals / 4) * modulePadding
    }

    static func leftWidth(in totalWidth: CGFloat) -> CGFloat {
        let available = max(0, totalWidth - bankGap - railAndInsets * 2
                            - gaps(for: leftCapacity) - gaps(for: centerCapacity))
        let ratio = CGFloat(leftCapacity) / CGFloat(leftCapacity + centerCapacity)
        return railAndInsets + gaps(for: leftCapacity) + available * ratio
    }
}

private enum BankDisplay: String, CaseIterable, Hashable {
    case overview = "Overview", faders = "Faders", sends = "Sends", config = "Config"
}

private enum RepeatSelect: String, CaseIterable, Hashable {
    case home = "Channel Home", busFX = "Bus FX", none = "Nothing"
}

private enum SetupTab: String, CaseIterable, Hashable {
    case audio = "Audio", surface = "Surface", monitor = "Monitor", remote = "Remote", midi = "MIDI"
}

private struct ChannelTransferRequest {
    let strip: StripID
    let copiesChannel: Bool

    var title: String { copiesChannel ? "Channel Copy" : "Channel Init" }
}

@MainActor
struct MixerView: View {
    @ObservedObject var model: MixerModel
    let displayOnly: Bool
    @State private var page: DeskPage = .channel
    @State private var selected: StripID?
    @State private var bankIDs: [String?] = [nil, nil]
    @State private var bankOffsets = [0, 0]
    @State private var shownBank = 0
    @State private var bankDisplay: BankDisplay = .overview
    @State private var bankSendTarget: StripID?
    @State private var spillOffset = 0
    @State private var selectedFXSlot = 0
    @State private var contextEffect: Int?
    @State private var surfaceLocked = false
    @State private var fineAdjustment: FineAdjustment?
    @State private var homeInsert: Bool?
    @State private var homeRevision = 0
    @State private var displayExpanded = false
    @State private var sofTarget: StripID?
    @State private var sofEnabled = false
    @State private var selectedGroup: GroupID?
    @State private var groupKind = 0
    @State private var routingInputs = false
    @State private var setupTab: SetupTab = .audio
    @State private var confirmingSoloInPlace = false
    @State private var transferRequest: ChannelTransferRequest?
    @State private var showingChannels = false
    @State private var phoneFXFocused = false
    @State private var faderShiftStep = 4
    @State private var fullFaderPaging = false
    @State private var alternativeSOF = false
    @State private var dcaSpillOnSelect = false
    @State private var autoSelectLeftFaders = false
    @State private var autoSelectCenterFaders = false
    @State private var repeatSelect = RepeatSelect.busFX
    @State private var preferHouseStageBank = true

    init(model: MixerModel, displayOnly: Bool = false) {
        self.model = model
        self.displayOnly = displayOnly
    }

    private var outputStrips: [MixerStrip] { model.strips.filter { (2...4).contains($0.id.kind) } }
    private var house: MixerStrip? { stereoOutput(startingAt: 1) ?? outputStrips.first { $0.id.kind == 3 } }
    private var stage: MixerStrip? { stereoOutput(startingAt: 3) }
    private var selectedStrip: MixerStrip? {
        model.strips.first { $0.id == selected } ?? model.strips.first
    }
    private var sofReference: MixerStrip? {
        guard sofEnabled else { return nil }
        if let sofTarget { return outputStrips.first { $0.id == sofTarget } }
        return selectedStrip
    }
    private var liveColor: Color { model.audioRunning ? .deskAccent : .deskWarn }
    private var appTitle: String { model.mixerTitle }

    private func stereoOutput(startingAt port: Int) -> MixerStrip? {
        let left = model.outputSource(port: port)
        let right = model.outputSource(port: port + 1)
        guard left.kind == right.kind, left.index == right.index, left.side == 0, right.side == 1 else { return nil }
        return outputStrips.first { $0.id.kind == left.kind && $0.id.index == left.index }
    }

    var body: some View {
        GeometryReader { area in
            if displayOnly {
                phoneSurface(width: area.size.width - 12)
                    .padding(6)
            } else {
                VStack(spacing: 8) {
                    displayArea
                        .frame(height: displayExpanded ? area.size.height - 16 : (area.size.height - 24) * 0.46)
                    if !displayExpanded { faderSurface.disabled(surfaceLocked) }
                }
                .padding(8)
            }
        }
        .foregroundStyle(Color.deskText)
        .background(Color.desk.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .tint(.deskAccent)
        .environment(\.registerFineAdjustment, { fineAdjustment = $0 })
        .onChange(of: page) { _ in fineAdjustment = nil }
        .onChange(of: selectedFXSlot) { _ in fineAdjustment = nil }
        .onChange(of: selected) { _ in
            fineAdjustment = nil
            contextEffect = nil
        }
        .onAppear {
            if !displayOnly {
                restoreBankPositions(preferHouseStage: preferHouseStageBank && model.showName == "Small Gig")
            }
        }
        .alert(appTitle,
               isPresented: Binding(get: { model.notice != nil }, set: { if !$0 { model.notice = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(model.notice ?? "") }
        .sheet(isPresented: $showingChannels) {
            EmptyView()
        }
    }

    @ViewBuilder
    private func phoneSurface(width: CGFloat) -> some View {
        if width >= 590 {
            HStack(spacing: 6) {
                ScrollView(.vertical) {
                    VStack(spacing: 4) { phoneNavigationKeys(width: 59) }
                }
                .frame(width: 59)
                phoneDisplay(wide: true)
                displaySideRail.disabled(surfaceLocked)
            }
        } else {
            let keyWidth = max(44, min(59, (width - 24) / CGFloat(DeskPage.displayKeys.count)))
            VStack(spacing: 6) {
                ScrollView(.horizontal) {
                    HStack(spacing: 4) { phoneNavigationKeys(width: keyWidth) }
                }
                .scrollIndicators(.visible)
                phoneDisplay(wide: false)
            }
        }
    }

    private func phoneNavigationKeys(width: CGFloat) -> some View {
        ForEach(DeskPage.displayKeys, id: \.self) { item in
            if item == .channel {
                SurfaceHoldKey(surfaceLocked ? "UNLOCK" : "HOME", heldAction: surfaceLocked ? "Unlock surface" : "Lock surface",
                               color: .deskSelect, active: surfaceLocked || page == .channel,
                               symbol: surfaceLocked ? "lock.fill" : item.icon,
                               tap: { if !surfaceLocked { page = .channel } },
                               hold: { surfaceLocked.toggle(); fineAdjustment = nil })
                    .font(.system(size: 9, weight: .bold))
                    .frame(width: width, height: 44)
                    .accessibilityHint(surfaceLocked ? "Hold to unlock the mixer surface" : "Hold to lock the mixer surface")
            } else {
                Button {
                    if item == .effects { phoneFXFocused = false }
                    page = item
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: item.icon)
                            .font(.system(size: 12, weight: .semibold))
                        Text(item.rawValue.uppercased())
                            .font(.system(size: 9, weight: .bold))
                    }
                }
                .buttonStyle(SurfaceKeyStyle(active: item == page))
                .frame(width: width, height: 44)
                .accessibilityLabel(item.rawValue)
                .accessibilityAddTraits(item == page ? .isSelected : [])
                .disabled(surfaceLocked)
            }
        }
    }

    private func phoneDisplay(wide: Bool) -> some View {
        VStack(spacing: 0) {
            phoneDisplayHeader(wide: wide)
            Divider().overlay(Color.deskLine)
            displayContent
                .frame(maxWidth: !wide && page == .channel ? 364 : .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.deskPanel, in: RoundedRectangle(cornerRadius: 10))
        .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(Color.deskLine, lineWidth: 1).allowsHitTesting(false) }
        .disabled(surfaceLocked)
        .overlay(alignment: .bottomTrailing) {
            if surfaceLocked {
                Label("Surface locked · Hold Home to unlock", systemImage: "lock.fill")
                    .font(.caption.bold())
                    .padding(8)
                    .background(Color.deskPanel, in: RoundedRectangle(cornerRadius: 6))
                    .foregroundStyle(Color.deskWarn)
                    .padding(7)
                    .allowsHitTesting(false)
            }
        }
    }

    private func phoneDisplayHeader(wide: Bool) -> some View {
        HStack(spacing: 5) {
            if page == .channel {
                Button { showingChannels = true } label: {
                    Label(selectedStrip.map(stripTitle) ?? "Channels", systemImage: "rectangle.grid.1x2")
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                        .frame(minHeight: 44)
                        .padding(.horizontal, 8)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Choose channel")
                .accessibilityValue(selectedStrip.map(stripTitle) ?? "None")
                if wide {
                    displayStepKey(-1)
                    displayStepKey(1)
                }
            } else {
                Text(page == .transfer ? transferRequest?.title ?? page.rawValue : page.rawValue)
                    .font(.subheadline.weight(.bold))
                    .lineLimit(1)
                    .padding(.leading, 8)
            }

            Spacer(minLength: 2)
            if !wide, fineAdjustment != nil {
                FineAdjustKey(adjustment: $fineAdjustment).frame(width: 38, height: 38)
            }
            displayStatusKeys
            phoneActions
            if wide {
                displayBrand
            } else {
                Text(appTitle)
                    .font(.caption.weight(.bold))
                    .accessibilityAddTraits(.isHeader)
            }
        }
        .padding(.horizontal, 6)
        .frame(minHeight: 46)
    }

    private var phoneActions: some View {
        Menu {
            Button("Channels") { showingChannels = true }
            if page == .channel, let strip = selectedStrip {
                Button("Previous Channel") { stepSelection(-1) }
                Button("Next Channel") { stepSelection(1) }
                Button("Initialize Channel") { beginTransfer(strip.id, copies: false) }
                Button("Copy Channel") { beginTransfer(strip.id, copies: true) }
            }
            Button("Clear All Solos") { model.clearSolo() }
            Picker("Meter source", selection: Binding(get: { model.mainMeterSource }, set: { model.setMainMeterSource($0) })) {
                ForEach(MainMeterSource.allCases) { source in Text(source.title).tag(source) }
            }
            if model.mainMeterSource.supportsTapSelection {
                Picker("Meter tap", selection: Binding(get: { model.mainMeterTap }, set: { model.setMainMeterTap($0) })) {
                    ForEach(MainMeterTap.allCases) { tap in Text(tap.title).tag(tap) }
                }
            }
            if let slot = activeTapSlot, model.fxTapTempoPeriod(slot: slot) != nil {
                Button("Tap Effect Tempo") { model.tapFXTempo(slot: slot) }
            }
            if model.audioRunning {
                Button("Stop Audio and Mute Outputs", role: .destructive) { model.muteOutputs() }
            }
        } label: {
            Image(systemName: "ellipsis.circle")
                .font(.callout.weight(.semibold))
                .frame(width: 44, height: 44)
        }
        .accessibilityLabel("Mixer actions")
    }

    private var displayArea: some View {
        HStack(spacing: 8) {
            VStack(spacing: 4) {
                ForEach(DeskPage.displayKeys, id: \.self) { item in
                    if item == .channel {
                        SurfaceHoldKey(surfaceLocked ? "UNLOCK" : "HOME", heldAction: surfaceLocked ? "Unlock surface" : "Lock surface",
                                       color: surfaceLocked ? .deskWarn : .deskSelect, active: surfaceLocked || page == .channel,
                                       symbol: surfaceLocked ? "lock.fill" : item.icon,
                                       tap: { if !surfaceLocked { page = .channel } },
                                       hold: { surfaceLocked.toggle(); fineAdjustment = nil })
                            .font(.system(size: 10, weight: .bold))
                            .accessibilityHint(surfaceLocked ? "Hold to unlock the mixer surface" : "Hold to lock the mixer surface")
                    } else {
                        Button { page = item } label: {
                            VStack(spacing: 3) {
                                Image(systemName: item.icon).font(.system(size: 12, weight: .semibold))
                                Text(item.rawValue.uppercased()).font(.system(size: 10, weight: .bold))
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                        .buttonStyle(SurfaceKeyStyle(active: page == item))
                        .accessibilityLabel(item.rawValue)
                        .accessibilityAddTraits(page == item ? .isSelected : [])
                        .disabled(surfaceLocked)
                    }
                }
            }
            .frame(width: 72)

            VStack(spacing: 0) {
                displayHeader
                Divider().overlay(Color.deskLine)
                displayContent
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .background(Color.deskPanel, in: RoundedRectangle(cornerRadius: 12))
            .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Color.deskLine, lineWidth: 1) }
            .disabled(surfaceLocked)
            .overlay(alignment: .bottomTrailing) {
                if surfaceLocked {
                    Label("Surface locked · Hold Home to unlock", systemImage: "lock.fill")
                        .font(.caption.bold())
                        .padding(8)
                        .background(Color.deskPanel, in: RoundedRectangle(cornerRadius: 6))
                        .foregroundStyle(Color.deskWarn)
                        .padding(7)
                        .allowsHitTesting(false)
                }
            }

            displaySideRail.disabled(surfaceLocked)
        }
    }

    @ViewBuilder
    private var displayContent: some View {
        switch page {
        case .channel: channelPage
        case .effects:
            EffectsPanel(model: model, selectedSlot: $selectedFXSlot,
                         displayOnly: displayOnly, focused: phoneFXFocused,
                         onSpill: { toggleSpill(.fx($0)) })
        case .meters: SurfaceMetersPanel(model: model, selectedStrip: selectedStrip?.id)
        case .routing: routingPage
        case .audio: audioPage
        case .show: showPage
        case .utility: utilityPage
        case .bank:
            if displayOnly { phoneMixSends }
            else { bankDisplayPage }
        case .groups: GroupPanel(model: model, selectedKind: $groupKind, selectedID: $selectedGroup)
        case .record: RecorderPanel()
        case .transfer:
            if let transferRequest {
                ChannelTransferPanel(model: model, request: transferRequest) {
                    page = .channel
                    self.transferRequest = nil
                }
                .id(transferRequest.copiesChannel)
            }
        }
    }

    private var phoneMixSends: some View {
        let destination = outputStrips.first { $0.id == bankSendTarget } ?? stage ?? house
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 10) {
                Menu {
                    ForEach(outputStrips) { target in
                        Button(stripTitle(target)) { bankSendTarget = target.id }
                    }
                } label: {
                    Label(destination.map(stripTitle) ?? "Choose mix", systemImage: "chevron.down")
                        .font(.headline)
                        .frame(minHeight: 44)
                }
                .accessibilityLabel("Destination mix")
                .accessibilityValue(destination.map(stripTitle) ?? "None")

                if let destination {
                    ForEach(model.strips) { source in
                        if let send = model.send(for: source.id, to: destination.id) {
                            DeskSection(stripTitle(source)) {
                                HStack {
                                    Button(send.enabled ? "Send On" : "Send Off") {
                                        model.setSendEnabled(source.id, destination.id, !send.enabled)
                                    }
                                    .buttonStyle(DeskButton(color: .deskSend, selected: send.enabled))
                                    .accessibilityLabel("\(stripTitle(source)) send to \(stripTitle(destination))")
                                    .accessibilityValue(send.enabled ? "On" : "Off")
                                    if send.isGroup {
                                        Text("Level follows the channel fader.")
                                            .font(.callout)
                                            .foregroundStyle(Color.deskDim)
                                    }
                                }
                                if !send.isGroup {
                                    DeskSlider("Send Level", value: send.level, range: -90...10, display: faderText(send.level)) {
                                        model.setSendLevel(source.id, destination.id, $0 <= -90 ? -144 : $0)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .padding(12)
        }
        .id(destination?.id)
    }

    private var displayHeader: some View {
        HStack(spacing: 7) {
            if page == .channel {
                Menu {
                    ForEach(model.strips) { strip in
                        Button(stripTitle(strip)) { selectStrip(strip.id) }
                    }
                } label: {
                    HStack(spacing: 7) {
                        if let strip = selectedStrip {
                            Text(stripTag(strip))
                                .font(.system(.caption2, design: .monospaced).weight(.bold))
                                .foregroundStyle(Color.channelTint(strip.colorIndex))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 4)
                                .background(Color.desk, in: RoundedRectangle(cornerRadius: 5))
                            if !strip.name.isEmpty { Text(strip.name) }
                        } else {
                            Text("Select Channel")
                        }
                        Image(systemName: "chevron.down").font(.caption2.weight(.bold))
                    }
                    .lineLimit(1)
                    .font(.system(size: 13, weight: .bold))
                    .frame(minHeight: 36)
                    .padding(.horizontal, 7)
                }
                .accessibilityLabel("Selected channel")
                .accessibilityValue(selectedStrip.map(stripTitle) ?? "None")

                displayStatusKeys
                displayStepKey(-1)
                displayStepKey(1)
                if let strip = selectedStrip {
                    transferKey("INIT", symbol: "arrow.counterclockwise", strip: strip.id, copies: false)
                    transferKey("COPY", symbol: "square.on.square", strip: strip.id, copies: true)
                }
            } else {
                Text(page == .transfer ? transferRequest?.title ?? page.rawValue : page.rawValue)
                    .font(.system(size: 14, weight: .bold)).padding(.leading, 5)
            }

            Spacer(minLength: 4)

            if let reference = sofReference {
                let direction = sofTarget != nil || reference.id.kind >= 2 ? "SOF" : "SENDS FROM"
                Text("\(direction) · \(stripTitle(reference))")
                    .font(.system(size: 11, weight: .bold))
                    .lineLimit(1)
                    .foregroundStyle(Color.deskSend)
                    .accessibilityIdentifier("active-sof-target")
            }

            if page != .channel { displayStatusKeys }

            displayBrand
        }
        .padding(.horizontal, 8)
        .frame(height: 46)
    }

    private var displayBrand: some View {
        VStack(alignment: .trailing, spacing: 1) {
            Text(appTitle).font(.system(size: 14, weight: .bold, design: .rounded))
            Text("UI Preview").font(.system(size: 10)).foregroundStyle(Color.deskDim)
        }
        .lineLimit(1)
        .frame(maxWidth: 104, alignment: .trailing)
    }

    private var displayStatusKeys: some View {
        let target: CGFloat = displayOnly ? 44 : 34
        return HStack(spacing: 3) {
            Button { setupTab = .audio; page = .audio } label: {
                Image(systemName: model.audioRunning ? "bolt.circle.fill" : "bolt.slash.circle")
                    .foregroundStyle(liveColor)
                    .frame(width: target, height: displayOnly ? 44 : 38)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(model.audioRunning ? "Audio running" : "Audio stopped")

            Button { page = .record } label: {
                Image(systemName: "record.circle")
                    .foregroundStyle(Color.deskDim)
                    .frame(width: target, height: displayOnly ? 44 : 38)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Recorder")
        }
    }

    private func displayStepKey(_ step: Int) -> some View {
        let previous = step < 0
        return Button { stepSelection(step) } label: {
            VStack(spacing: 2) {
                Image(systemName: previous ? "chevron.left" : "chevron.right").font(.system(size: 11, weight: .semibold))
                Text(previous ? "PREV" : "NEXT").font(.system(size: 8, weight: .bold))
            }
        }
        .buttonStyle(SurfaceKeyStyle())
        .frame(width: 40, height: 36)
        .accessibilityLabel(previous ? "Previous channel" : "Next channel")
    }

    private func transferKey(_ title: String, symbol: String, strip: StripID, copies: Bool) -> some View {
        Button { beginTransfer(strip, copies: copies) } label: {
            VStack(spacing: 2) {
                Image(systemName: symbol).font(.system(size: 11))
                Text(title).font(.system(size: 8, weight: .bold))
            }
        }
        .buttonStyle(SurfaceKeyStyle())
        .frame(width: 39, height: 36)
        .accessibilityLabel(copies ? "Copy selected channel" : "Initialize selected channel")
    }

    private func beginTransfer(_ strip: StripID, copies: Bool) {
        transferRequest = ChannelTransferRequest(strip: strip, copiesChannel: copies)
        page = .transfer
    }

    private var activeTapSlot: Int? {
        page == .effects ? selectedFXSlot : page == .channel ? contextEffect : nil
    }

    private var displaySideRail: some View {
        let levels = model.mainMeterLevels(selected: selectedStrip?.id)
        let meterTitle = model.mainMeterSource.title
        return VStack(spacing: 6) {
            Button("CLR SOLO") { model.clearSolo() }
                .buttonStyle(SurfaceKeyStyle(color: .deskWarn, active: hasSolo))
                .font(.system(size: 9, weight: .bold))
                .frame(maxWidth: .infinity)
                .frame(height: 40)
                .accessibilityLabel("Clear all solos")

            if let listen = model.listening {
                Text(analysisBadge(listen.mode))
                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                    .foregroundStyle(Color.deskWarn)
                    .tracking(-0.2)
                    .lineLimit(1)
            }

            VStack(spacing: 2) {
                Text("L  R")
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .foregroundStyle(Color.deskDim)
                MeterPair(left: levels.left, right: levels.right, padding: 0)
            }
            .accessibilityLabel("\(meterTitle) meter")

            Menu {
                Picker("Meter source", selection: Binding(get: { model.mainMeterSource }, set: { model.setMainMeterSource($0) })) {
                    ForEach(MainMeterSource.allCases) { source in Text(source.title).tag(source) }
                }
                if model.mainMeterSource.supportsTapSelection {
                    Divider()
                    Picker("Meter tap", selection: Binding(get: { model.mainMeterTap }, set: { model.setMainMeterTap($0) })) {
                        ForEach(MainMeterTap.allCases) { tap in Text(tap.title).tag(tap) }
                    }
                }
            } label: {
                Text(meterTitle.uppercased())
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .frame(maxWidth: .infinity, minHeight: 33)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .background(Color.deskControl, in: RoundedRectangle(cornerRadius: 5))
            }
            .accessibilityLabel("Meter source")
            .accessibilityValue(meterTitle)

            FineAdjustKey(adjustment: $fineAdjustment)
                .frame(height: 44)

            if let tapSlot = activeTapSlot, let period = model.fxTapTempoPeriod(slot: tapSlot), period > 0 {
                Button {
                    model.tapFXTempo(slot: tapSlot)
                } label: {
                    VStack(spacing: 1) {
                        Text("TAP")
                        Text("\((60_000 / period).formatted(.number.precision(.fractionLength(0)))) BPM")
                    }
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                }
                .buttonStyle(SurfaceKeyStyle(color: .deskBank, active: true))
                .frame(height: 35)
                .accessibilityLabel("Tap effect tempo")
            }

            if model.audioRunning {
                Button { model.muteOutputs() } label: {
                    Image(systemName: "speaker.slash.fill")
                }
                .buttonStyle(SurfaceKeyStyle(color: .deskMute))
                .frame(height: 36)
                .accessibilityLabel("Stop audio and mute all outputs")
            }

            if !displayOnly {
                Button { displayExpanded.toggle() } label: {
                    VStack(spacing: 3) {
                        Image(systemName: displayExpanded ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                            .font(.system(size: 12, weight: .semibold))
                        Text(displayExpanded ? "SHOW BANKS" : "EXPAND")
                            .font(.system(size: 8, weight: .bold))
                            .lineLimit(1)
                    }
                }
                .buttonStyle(SurfaceKeyStyle(active: displayExpanded))
                .frame(height: 44)
                .accessibilityLabel(displayExpanded ? "Show fader panels" : "Expand display")
                .accessibilityHint(displayExpanded ? "Return to the two-panel mixer" : "Give the current page more room to scroll")
            }
        }
        .frame(width: displayOnly ? 52 : 64)
    }

    private func analysisBadge(_ mode: MixerListenMode) -> String {
        switch mode {
        case .eqBand: "BAND SOLO"
        case .crossover: "XOVER SOLO"
        case .gateKey, .dynamicsKey: "KEY SOLO"
        }
    }

    private var hasSolo: Bool {
        model.listening != nil || model.strips.contains { $0.solo } || model.groups.contains { $0.solo }
    }

    private var utilityPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                DeskSection("Audio") {
                    Text(model.audioStatus).foregroundStyle(Color.deskDim)
                    Button("Open Setup") { page = .audio }.buttonStyle(DeskButton())
                }

                DeskSection("Mixer Controls") {
                    HStack {
                        Button("DCAs and Mute Groups") { page = .groups }.buttonStyle(DeskButton())
                        Button("Recorder") { page = .record }.buttonStyle(DeskButton())
                    }
                }
            }
            .padding(12)
        }
    }

    private func stepSelection(_ direction: Int) {
        guard !model.strips.isEmpty else { return }
        let index = model.strips.firstIndex { $0.id == selectedStrip?.id } ?? 0
        let next = (index + direction + model.strips.count) % model.strips.count
        selectStrip(model.strips[next].id)
    }

    private func layers(in section: Int) -> [SurfaceLayer] {
        let layers = model.surfaceLayers(section: section)
        guard section == 1, let house, let stage, house.id != stage.id,
              let mainLayer = layers.first(where: { $0.id == "out-1" }),
              !mainLayer.slots.prefix(2).elementsEqual([.strip(house.id), .strip(stage.id)]) else { return layers }
        let slots: [SurfaceFader] = [.strip(house.id), .strip(stage.id)] + mainLayer.slots.dropFirst(2).filter {
            $0 != .strip(house.id) && $0 != .strip(stage.id)
        }
        let outputs = SurfaceLayer(id: "gigxer-mix-outputs", title: "House / Stage", slots: slots)
        return layers + [outputs]
    }

    private func currentLayer(in section: Int, layers: [SurfaceLayer]) -> SurfaceLayer? {
        if section == 0, let spill = model.surfaceSpill { return spill }
        if let id = bankIDs[section], let layer = layers.first(where: { $0.id == id }) { return layer }
        if section == 0 { return layers.first }
        return layers.first { $0.id == "gigxer-mix-outputs" } ?? layers.first { $0.id == "out-1" } ?? layers.first
    }

    private func layerKey(_ layer: SurfaceLayer) -> String {
        if layer.id.hasPrefix("in-") {
            return layer.title.replacingOccurrences(of: "CH ", with: "")
                .replacingOccurrences(of: " · AUX 1-8", with: "\nAUX IN")
        }
        switch layer.id {
        case "bus-1": return "BUS\nMASTER"
        case "out-1": return "MAIN\nMATRIX"
        case "dca-1": return "DCA"
        case "aux": return "AUX IN"
        case "user-1": return "USER 1"
        case "user-2": return "USER 2"
        case "gigxer-mix-outputs": return "HOUSE\nSTAGE"
        default: return layer.title
        }
    }

    private func selectLayer(_ id: String, in section: Int) {
        if section == 0 { model.endSurfaceSpill() }
        bankIDs[section] = id
        if section == 1 { preferHouseStageBank = id == "gigxer-mix-outputs" }
        setBankOffset(0, in: section)
    }

    private func restoreBankPositions(preferHouseStage: Bool) {
        for section in bankIDs.indices {
            let saved = model.surfaceLayerSelection(section: section)
            let useHouseStage = section == 1 && preferHouseStage
                && layers(in: section).contains { $0.id == "gigxer-mix-outputs" }
            bankIDs[section] = useHouseStage ? "gigxer-mix-outputs" : saved.id
            bankOffsets[section] = useHouseStage ? 0 : max(0, saved.offset)
        }
    }

    private func setBankOffset(_ offset: Int, in section: Int) {
        if section == 0 && model.surfaceSpill != nil {
            spillOffset = offset
            return
        }
        bankOffsets[section] = offset
        if let id = currentLayer(in: section, layers: layers(in: section))?.id, id != "gigxer-mix-outputs" {
            model.setSurfaceLayerSelection(section: section, id: id, offset: offset)
        }
    }

    private func toggleSpill(_ spill: SurfaceSpill) {
        if displayOnly, case let .fx(slot) = spill {
            if page == .effects, selectedFXSlot == slot, phoneFXFocused {
                phoneFXFocused = false
            } else {
                openEffect(slot)
                phoneFXFocused = true
            }
            return
        }
        spillOffset = 0
        model.toggleSurfaceSpill(spill)
        displayExpanded = false
    }

    private func selectStrip(_ id: StripID) {
        if id != selectedStrip?.id { homeInsert = nil }
        selected = id
        selectedGroup = nil
    }

    private func openHome(_ id: StripID) {
        selectStrip(id)
        homeInsert = nil
        homeRevision += 1
        page = .channel
    }

    private func pressStripSelect(_ id: StripID) {
        if selectedGroup != nil || selectedStrip?.id != id {
            selectStrip(id)
            return
        }
        guard repeatSelect != .none else { return }
        openHome(id)
        if repeatSelect == .busFX && id.kind >= 2 {
            homeInsert = (model.insert(for: id, post: false)?.slot ?? -1) < 0
        }
    }

    private func toggleSOF() {
        sofEnabled.toggle()
        sofTarget = nil
    }

    private func pressSOF() {
        if !alternativeSOF || sofEnabled { toggleSOF() }
    }

    private func holdSOF() {
        if alternativeSOF {
            sofEnabled = true
            sofTarget = nil
        } else {
            toggleSOF()
        }
    }

    private func openSends(_ id: StripID) {
        if displayOnly {
            bankSendTarget = id
            page = .bank
            return
        }
        sofTarget = id
        sofEnabled = true
        displayExpanded = false
    }

    private func sofSend(for visible: StripID) -> FaderSend? {
        guard let reference = sofReference?.id else { return nil }
        if model.send(for: visible, to: reference) != nil {
            return FaderSend(source: visible, destination: reference)
        }
        if sofTarget == nil, model.send(for: reference, to: visible) != nil {
            return FaderSend(source: reference, destination: visible)
        }
        return nil
    }

    private var faderSurface: some View {
        GeometryReader { area in
            let width = max(0, area.size.width - FaderPanelMetrics.bankGap)
            let leftWidth = min(width, FaderPanelMetrics.leftWidth(in: area.size.width))
            HStack(spacing: FaderPanelMetrics.bankGap) {
                surfaceBank(0, capacity: FaderPanelMetrics.leftCapacity).frame(width: leftWidth)
                surfaceBank(1, capacity: FaderPanelMetrics.centerCapacity).frame(width: width - leftWidth)
            }
        }
    }

    private func surfaceBank(_ section: Int, capacity: Int) -> some View {
        GeometryReader { area in
            let bankLayers = layers(in: section)
            let layer = currentLayer(in: section, layers: bankLayers)
            let slots = layer?.slots ?? []
            let remaining = max(1, area.size.width - FaderPanelMetrics.railAndInsets)
            let visible = (1...capacity).last { count in
                CGFloat(count) * FaderPanelMetrics.minimumStripWidth + FaderPanelMetrics.gaps(for: count) <= remaining
            } ?? 1
            let end = max(0, slots.count - visible)
            let start = min(layer?.id == "spill" ? spillOffset : bankOffsets[section], end)
            let width = (remaining - FaderPanelMetrics.gaps(for: visible)) / CGFloat(visible)
            HStack(spacing: FaderPanelMetrics.railGap) {
                bankRail(section, bankLayers: bankLayers, layer: layer, start: start, end: end, visible: visible)
                    .frame(width: FaderPanelMetrics.railWidth)
                HStack(spacing: FaderPanelMetrics.stripGap) {
                    ForEach(0..<visible, id: \.self) { slot in
                        let index = start + slot
                        surfaceFader(slots.indices.contains(index) ? slots[index] : .empty,
                                     autoSelect: section == 0 ? autoSelectLeftFaders : autoSelectCenterFaders)
                            .id(index)
                            .frame(width: width)
                            .padding(.leading, slot > 0 && slot.isMultiple(of: 4) ? FaderPanelMetrics.modulePadding : 0)
                    }
                }
                .id(layer?.id)
                .frame(maxHeight: .infinity)
            }
            .padding(FaderPanelMetrics.bankInset)
            .background(Color.deskPanel.opacity(0.45), in: RoundedRectangle(cornerRadius: 10))
        }
    }

    private func showBank(_ section: Int, display: BankDisplay) {
        shownBank = section
        bankDisplay = display
        page = .bank
    }

    private func bankRail(_ section: Int, bankLayers: [SurfaceLayer], layer: SurfaceLayer?, start: Int, end: Int, visible: Int) -> some View {
        let step = fullFaderPaging ? visible : faderShiftStep
        return VStack(spacing: 3) {
            SurfaceHoldKey("VIEW", heldAction: "Configure bank", active: page == .bank && shownBank == section,
                           tap: { showBank(section, display: .overview) }, hold: { showBank(section, display: .config) })
                .frame(height: 34)
                .frame(height: FaderPanelMetrics.namePlateHeight - 4)
                .accessibilityLabel(section == 0 ? "View left bank" : "View center bank")
                .accessibilityHint("Hold to configure the bank")

            if section == 0, let spill = model.surfaceSpill {
                Button { model.endSurfaceSpill() } label: {
                    Text("EXIT\nSPILL").frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .buttonStyle(SurfaceKeyStyle(color: .deskSend, active: true))
                .frame(height: 36)
                .accessibilityLabel("Exit \(spill.title) spill")
            }

            if section == 1 {
                Text("SENDS ON FADERS")
                    .font(.system(size: 7, weight: .semibold))
                    .foregroundStyle(Color.deskDim)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityHidden(true)
                SurfaceHoldKey("SOF\nFLIP", heldAction: "Enable standard sends on faders", color: .deskSend,
                               active: sofEnabled, tap: pressSOF, hold: holdSOF)
                    .frame(height: 36)
                    .accessibilityLabel("Sends on faders")
                    .accessibilityValue(sofEnabled ? "On" : "Off")
                    .accessibilityIdentifier("sof-flip")
            }

            GeometryReader { area in
                let visibleLayers = max(1, min(8, bankLayers.count))
                let keyHeight = max(24, min(37, (area.size.height - 3 * CGFloat(visibleLayers - 1)) / CGFloat(visibleLayers)))
                ScrollView {
                    VStack(spacing: 3) {
                        ForEach(bankLayers) { key in
                            Button(layerKey(key)) { selectLayer(key.id, in: section) }
                                .buttonStyle(SurfaceKeyStyle(color: .deskBank, active: key.id == layer?.id))
                                .frame(height: keyHeight)
                                .accessibilityLabel(key.title)
                                .accessibilityAddTraits(key.id == layer?.id ? .isSelected : [])
                        }
                    }
                    .padding(.trailing, 4)
                }
                .scrollIndicators(.visible)
                .accessibilityHint("Scroll for more fader layers")
            }

            SurfaceHoldKey("◀ \(step)", heldAction: "Jump to first faders",
                           tap: { setBankOffset(max(0, start - step), in: section) }, hold: { setBankOffset(0, in: section) })
                .frame(height: 30)
                .disabled(start == 0)
                .accessibilityLabel(section == 0 ? "Previous \(step) faders on the left" : "Previous \(step) faders in the center")
            SurfaceHoldKey("\(step) ▶", heldAction: "Jump to last faders",
                           tap: { setBankOffset(min(end, start + step), in: section) }, hold: { setBankOffset(end, in: section) })
                .frame(height: 30)
                .disabled(start == end)
                .accessibilityLabel(section == 0 ? "Next \(step) faders on the left" : "Next \(step) faders in the center")
        }
        .font(.system(size: 10, weight: .bold, design: .monospaced))
        .multilineTextAlignment(.center)
        .padding(3)
        .background(Color.deskPanel, in: RoundedRectangle(cornerRadius: 8))
    }

    private var bankDisplayPage: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                ForEach(BankDisplay.allCases, id: \.self) { tab in
                    Button(tab.rawValue) { bankDisplay = tab }
                        .buttonStyle(DeskButton(selected: bankDisplay == tab, horizontal: 8))
                        .accessibilityAddTraits(bankDisplay == tab ? .isSelected : [])
                }
                Spacer(minLength: 0)
                Button("Mute Groups") { groupKind = 1; page = .groups }
                    .buttonStyle(DeskButton(horizontal: 8))
            }
            .padding(.horizontal, 8)

            if let layer = currentLayer(in: shownBank, layers: layers(in: shownBank)) {
                switch bankDisplay {
                case .overview: bankOverview(layer)
                case .faders: bankFaderPreview(layer)
                case .sends: bankSends(layer)
                case .config:
                    SurfaceLayerConfigPanel(model: model, section: shownBank, layer: layer, selectedStrip: selectedStrip?.id)
                        .id("\(shownBank)/\(layer.id)")
                }
            }
        }
        .padding(.top, 6)
    }

    private func bankOverview(_ layer: SurfaceLayer) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text(layer.title).font(.headline)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 122), spacing: 7)], spacing: 7) {
                    ForEach(layer.slots.indices, id: \.self) { index in
                        overviewSlot(layer.slots[index])
                    }
                }
                if layer.slots.isEmpty {
                    Text("This layer has no assigned controls.").foregroundStyle(Color.deskDim)
                }
            }
            .padding(12)
        }
    }

    private func bankFaderPreview(_ layer: SurfaceLayer) -> some View {
        ScrollView([.horizontal, .vertical]) {
            HStack(spacing: 4) {
                ForEach(layer.slots.indices, id: \.self) { index in
                    surfaceFader(layer.slots[index]).frame(width: 54, height: 275)
                }
            }
            .padding(8)
        }
        .id(layer.id)
    }

    private func bankSends(_ layer: SurfaceLayer) -> some View {
        let target = outputStrips.first { $0.id == bankSendTarget } ?? stage ?? outputStrips.first
        let available = layer.slots.compactMap { entry -> MixerStrip? in
            guard case let .strip(id) = entry, let target, model.send(for: id, to: target.id) != nil else { return nil }
            return model.strips.first { $0.id == id }
        }
        return VStack(alignment: .leading, spacing: 3) {
            Menu {
                ForEach(outputStrips) { destination in
                    Button(stripTitle(destination)) { bankSendTarget = destination.id }
                }
            } label: {
                Label(target.map(stripTitle) ?? "Select Destination", systemImage: "chevron.down")
                    .font(.subheadline.bold())
                    .frame(minHeight: 36)
            }
            .padding(.horizontal, 12)

            if let target, !available.isEmpty {
                ScrollView([.horizontal, .vertical]) {
                    HStack(spacing: 4) {
                        ForEach(available.indices, id: \.self) { index in
                            let source = available[index]
                            channelFader(source, send: FaderSend(source: source.id, destination: target.id))
                                .frame(width: 54, height: 275)
                        }
                    }
                    .padding(.horizontal, 8)
                }
                .id(target.id)
            } else {
                Text("No faders in this layer send to the chosen mix.")
                    .font(.callout).foregroundStyle(Color.deskDim).padding(12)
            }
        }
    }

    @ViewBuilder
    private func overviewSlot(_ slot: SurfaceFader) -> some View {
        switch slot {
        case let .strip(id):
            if let strip = model.strips.first(where: { $0.id == id }) {
                Button(stripTitle(strip)) { openHome(id) }
                    .buttonStyle(DeskButton(selected: selected == id, horizontal: 7))
            }
        case let .dca(index):
            if let group = model.groups.first(where: { $0.id == GroupID(kind: 0, index: index) }) {
                Button(group.name) { selectedGroup = group.id; groupKind = 0; page = .groups }
                    .buttonStyle(DeskButton(horizontal: 7))
            }
        case let .send(source, destination, _):
            Button("Send · \(stripTag(source, in: model.strips)) → \(stripTag(destination, in: model.strips))") { openSends(destination) }
                .buttonStyle(DeskButton(color: .deskSend, horizontal: 7))
        case let .selectedSend(destination, _):
            Button("Send · \(stripTag(destination, in: model.strips))") { openSends(destination) }
                .buttonStyle(DeskButton(color: .deskSend, horizontal: 7))
        case let .fxParameter(slot, _):
            Button("FX \(slot + 1)") { openEffect(slot) }.buttonStyle(DeskButton(horizontal: 7))
        case let .midi(channel, cc):
            Text("MIDI \(channel + 1) · CC \(cc)").font(.caption).foregroundStyle(Color.deskDim)
        case .empty:
            Color.clear.frame(height: 44).accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private func surfaceFader(_ slot: SurfaceFader, autoSelect: Bool = false) -> some View {
        switch slot {
        case let .strip(id):
            if let strip = model.strips.first(where: { $0.id == id }) {
                channelFader(strip, send: sofSend(for: id), autoSelect: autoSelect)
            } else { emptyFader() }
        case let .dca(index):
            if let group = model.groups.first(where: { $0.id == GroupID(kind: 0, index: index) }) {
                groupFader(group)
            } else { emptyFader() }
        case let .send(source, destination, useDestination):
            let displayed = useDestination ? destination : source
            if let strip = model.strips.first(where: { $0.id == displayed }) {
                channelFader(strip, send: FaderSend(source: source, destination: destination))
            } else { emptyFader() }
        case let .selectedSend(destination, _):
            if let source = selectedStrip?.id, let strip = model.strips.first(where: { $0.id == destination }) {
                channelFader(strip, send: FaderSend(source: source, destination: destination))
            } else { emptyFader() }
        case let .fxParameter(slot, parameter):
            if let control = model.fxParameters(slot: slot).first(where: { $0.id == parameter }) {
                fxFader(slot: slot, parameter: control)
            } else { emptyFader() }
        case let .midi(channel, cc):
            midiFader(channel: channel, cc: cc)
        case .empty:
            emptyFader()
        }
    }

    private func emptyFader(_ label: String = "", detail: String = "") -> some View {
        VStack(spacing: 4) {
            Text(label).font(.system(size: 9, weight: .bold))
            Text(detail).font(.system(size: 9, design: .monospaced))
            Spacer()
        }
        .padding(.top, 10)
        .foregroundStyle(Color.deskDim)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.deskPanel.opacity(0.5), in: RoundedRectangle(cornerRadius: 7))
        .accessibilityHidden(label.isEmpty)
    }

    private func midiFader(channel: Int, cc: Int) -> some View {
        emptyFader("MIDI \(channel + 1)", detail: "CC \(cc)")
    }

    private func fxFader(slot: Int, parameter: MixerParameter) -> some View {
        VStack(spacing: 8) {
            Button { openEffect(slot) } label: {
                VStack(spacing: 3) {
                    Text("FX \(slot + 1)").font(.system(size: 9, weight: .bold))
                    Text(parameter.name).font(.system(size: 10)).lineLimit(2)
                }
                .frame(maxWidth: .infinity, minHeight: 52)
            }
            .buttonStyle(SurfaceKeyStyle())
            Button("RESET") { model.resetFXParameter(slot: slot, parameter: parameter.id) }
                .buttonStyle(SurfaceKeyStyle())
                .font(.system(size: 8, weight: .bold, design: .monospaced))
                .frame(height: 28)
                .accessibilityLabel("Reset \(parameter.name) to its default")
            VerticalFader(value: parameter.position, color: .deskAccent, title: parameter.name,
                          linear: true, displayValue: parameter.valueText) {
                model.setFXParameterPosition(slot: slot, parameter: parameter.id, position: $0)
            }
            Text(parameter.valueText)
                .font(.system(size: 9, design: .monospaced))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(3)
        .background(Color.deskPanel, in: RoundedRectangle(cornerRadius: 7))
    }

    private func channelFader(_ strip: MixerStrip, send pair: FaderSend?, autoSelect: Bool = false) -> some View {
        let send = pair.flatMap { model.send(for: $0.source, to: $0.destination) }
        let inSOF = pair != nil
        let master = strip.id == house?.id || strip.id == stage?.id
        let name = strip.name.isEmpty ? stripTag(strip) : strip.name
        return StripCard(
            label: stripTag(strip),
            name: name,
            sourceBadge: faderSourceBadge(strip),
            focused: selectedGroup == nil && strip.id == selectedStrip?.id,
            accent: inSOF ? .deskSend : .deskAccent,
            labelTint: .channelTint(strip.colorIndex),
            value: inSOF ? send.flatMap { $0.isGroup ? nil : $0.level } : strip.fader,
            meter: StripMeterReading(left: strip.levelLeft, right: strip.stereo ? strip.levelRight : -144,
                                     reduction: strip.dynamicsReductionDb, gateActive: strip.gateActive),
            status: inSOF ? send.map { $0.mode.rawValue.uppercased() } ?? "—" : nil,
            isMaster: master,
            muteLabel: inSOF ? (send?.enabled == true ? "SEND ON" : "SEND OFF") : "MUTE",
            muteOn: inSOF ? send?.enabled == false : strip.muted,
            inheritedMute: !inSOF && strip.inheritedMute,
            soloOn: strip.solo,
            onOpen: { openHome(strip.id) },
            onSelect: { pressStripSelect(strip.id) },
            onHoldSelect: alternativeSOF && strip.id.kind >= 2 ? {
                selectStrip(strip.id)
                openSends(strip.id)
            } : nil,
            onFader: { value in
                if let pair { model.setSendLevel(pair.source, pair.destination, value) }
                else {
                    if autoSelect && selectedStrip?.id != strip.id { selectStrip(strip.id) }
                    model.setFader(strip.id, value)
                }
            },
            onMute: inSOF && send == nil ? nil : {
                if let pair, let send { model.setSendEnabled(pair.source, pair.destination, !send.enabled) }
                else if pair == nil { model.pressMute(strip.id) }
            },
            onSolo: inSOF ? nil : { model.setSolo(strip.id, !strip.solo) }
        ) {
            Button("Open Home") { openHome(strip.id) }
            if strip.id.kind >= 2 {
                Button("Show Sends to \(name)") { openSends(strip.id) }
            }
            if strip.id.kind < 4 {
                Button("Spill Sends from \(name)") { toggleSpill(.sends(strip.id)) }
            }
            if strip.id.kind >= 2 {
                let spill: SurfaceSpill = strip.id.kind == 2 ? .bus(strip.id.index)
                    : strip.id.kind == 3 ? .main(strip.id.index) : .matrix(strip.id.index)
                Button("Spill \(name) Inputs") { toggleSpill(spill) }
            }
        }
        .id(pair)
    }

    private func faderSourceBadge(_ strip: MixerStrip) -> String? {
        guard strip.id.kind <= 1, strip.activeInput > 0 else { return nil }
        let alternate = strip.usingAltInput ? "ALT " : ""
        let input = strip.activeInput
        if model.audioDevice == .builtIn && input == 1 { return alternate + "MIC" }
        if strip.stereo && strip.activeInputRight > 0 {
            return "\(alternate)IN \(input)/\(strip.activeInputRight)"
        }
        return "\(alternate)IN \(input)"
    }

    private func groupFader(_ group: MixerGroup) -> some View {
        StripCard(
            label: groupTag(group.id), name: group.name, focused: selectedGroup == group.id || model.surfaceSpillTarget == .dca(group.id.index),
            accent: .deskAccent, labelTint: .deskAccent, value: group.fader, meter: nil, status: nil, isMaster: false,
            muteLabel: "MUTE", muteOn: group.muted, soloOn: group.solo,
            onOpen: { selectedGroup = group.id; groupKind = 0; page = .groups },
            onSelect: {
                if dcaSpillOnSelect { toggleSpill(.dca(group.id.index)) }
                else { selectedGroup = group.id }
            },
            onFader: { model.setGroupFader(group.id, $0) },
            onMute: { model.setGroupMute(group.id, !group.muted) },
            onSolo: { model.setGroupSolo(group.id, !group.solo) }
        ) {
            Button("Spill DCA Members") { toggleSpill(.dca(group.id.index)) }
        }
    }

    @ViewBuilder
    private var channelPage: some View {
        if let strip = selectedStrip {
            ChannelEditor(model: model, strip: strip, initialInsert: homeInsert, displayOnly: displayOnly, onShowSends: openSends,
                          onOpenEffect: openEffect, onSpillEffect: { toggleSpill(.fx($0)) },
                          onContextEffect: { contextEffect = $0 },
                          onOpenMonitorSetup: { setupTab = .monitor; page = .audio })
                .id("\(strip.id.kind):\(strip.id.index)/\(homeRevision)")
                .padding(8)
        } else {
            Text("No channels in this show.").foregroundStyle(Color.deskDim)
        }
    }

    private func openEffect(_ slot: Int) {
        selectedFXSlot = slot
        contextEffect = nil
        fineAdjustment = nil
        phoneFXFocused = false
        page = .effects
    }

    private var routingPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Routing").font(.largeTitle.bold())
                standardRoutingPages
            }
            .frame(maxWidth: 920)
            .padding(displayOnly ? 12 : 22)
            .frame(maxWidth: .infinity)
        }
    }

    private var standardRoutingPages: some View {
        Group {
                HStack(spacing: 8) {
                    Button("Inputs") { routingInputs = true }
                        .buttonStyle(DeskButton(selected: routingInputs))
                        .accessibilityAddTraits(routingInputs ? .isSelected : [])
                    Button("Outputs") { routingInputs = false }
                        .buttonStyle(DeskButton(selected: !routingInputs))
                        .accessibilityAddTraits(routingInputs ? [] : .isSelected)
                }

                if routingInputs {
                    inputRoutingPage
                } else {
                    outputRoutingPage
                }
        }
    }

    @ViewBuilder
    private var inputRoutingPage: some View {
        if model.audioDevice == .builtIn {
            Text("The built-in microphone is Input 1.")
                .foregroundStyle(Color.deskDim)
        } else if model.inputChannels == 0 {
            Text("Showing an example USB input patch.")
                .foregroundStyle(Color.deskDim)
        }

        let channels = model.strips.filter { $0.id.kind == 0 }
        let auxInputs = model.strips.filter { $0.id.kind == 1 }
        inputRoutes("Channels", strips: channels)
        if !auxInputs.isEmpty {
            inputRoutes("Aux inputs", strips: auxInputs)
        }
    }

    private func inputRoutes(_ title: String, strips: [MixerStrip]) -> some View {
        DeskSection(title) {
            ForEach(strips) { strip in
                let count = model.routeInputCount
                let alternate = false
                let left = alternate ? strip.altInput : strip.mainInput
                let right = alternate ? strip.altInputRight : strip.mainInputRight
                HStack(spacing: 12) {
                    Text(stripTag(strip))
                        .font(.system(.caption, design: .monospaced).weight(.semibold))
                        .foregroundStyle(Color.deskAccent)
                        .frame(width: 54, alignment: .leading)
                    Text(strip.name.isEmpty ? stripTag(strip) : strip.name)
                        .font(.body.weight(.semibold))
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    inputRouteMenu("Left", port: left, count: count, unpatched: "Off") { port in
                        let paired = port == 0 ? 0 : right
                        if alternate { model.setAltInput(strip.id, left: port, right: paired) }
                        else { model.setInput(strip.id, left: port, right: paired) }
                    }
                    inputRouteMenu("Right", port: right, count: count, unpatched: "Mono") { port in
                        if alternate { model.setAltInput(strip.id, left: left, right: port) }
                        else { model.setInput(strip.id, left: left, right: port) }
                    }
                    .disabled(left == 0)
                }
                if strip.id != strips.last?.id { Divider().overlay(Color.deskLine) }
            }
        }
    }

    private func inputRouteMenu(_ side: String, port: Int, count: Int, unpatched: String,
                                update: @escaping (Int) -> Void) -> some View {
        Menu {
            ForEach(0...count, id: \.self) { choice in
                let title = choice == 0 ? unpatched : model.audioDevice.inputTitle(choice)
                Button { update(choice) } label: {
                    if port == choice { Label(title, systemImage: "checkmark") }
                    else { Text(title) }
                }
            }
            if port > count {
                Label("Saved Source \(port)", systemImage: "checkmark")
            }
        } label: {
            let value = port > count ? "Saved Source \(port)" : port > 0 ? model.audioDevice.inputTitle(port) : unpatched
            Label("\(side) · \(value)", systemImage: "chevron.up.chevron.down")
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .frame(minHeight: 44)
        }
    }

    @ViewBuilder
    private var outputRoutingPage: some View {
        if model.audioDevice == .usb && model.outputChannels == 0 {
            Text("Showing an example USB output patch.")
                .foregroundStyle(Color.deskDim)
        }

        DeskSection(model.audioDevice == .builtIn ? "Built-in Speakers" : "USB outputs") {
            let routes = model.strips.filter { (2...4).contains($0.id.kind) }
            ForEach(1...model.routeOutputCount, id: \.self) { port in
                HStack(spacing: 12) {
                    Text("\(port)")
                        .font(.system(.headline, design: .monospaced))
                        .foregroundStyle(Color.deskAccent)
                        .frame(width: 38, height: 38)
                        .background(Color.deskAccent.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
                    Text("Output \(port)").font(.body.weight(.semibold))
                    Spacer()
                    let route = model.outputSource(port: port)
                    Menu {
                        Button("Off") {
                            model.setOutput(port: port, source: OutputSource(kind: -1, index: 0, side: 0))
                        }
                        if model.inputChannels > 0 {
                            Menu("Direct Input") {
                                ForEach(1...model.inputChannels, id: \.self) { source in
                                    Button(model.audioDevice.inputTitle(source)) {
                                        model.setOutput(port: port, source: OutputSource(kind: 0, index: source - 1, side: 0))
                                    }
                                }
                            }
                        }
                        ForEach(routes) { strip in
                            Menu("\(stripTag(strip)) · \(strip.name)") {
                                Button("Left") {
                                    model.setOutput(port: port, source: OutputSource(kind: strip.id.kind, index: strip.id.index, side: 0))
                                }
                                Button("Right") {
                                    model.setOutput(port: port, source: OutputSource(kind: strip.id.kind, index: strip.id.index, side: 1))
                                }
                            }
                        }
                    } label: {
                        Label(routeTitle(route), systemImage: "chevron.up.chevron.down")
                            .frame(minHeight: 44)
                    }
                }
                if port < model.routeOutputCount { Divider().overlay(Color.deskLine) }
            }
        }
    }

    private func routeTitle(_ route: OutputSource) -> String {
        guard route.kind >= 0 else { return "Off" }
        if route.kind == 0 { return "\(model.audioDevice.inputTitle(route.index + 1)) · Direct" }
        if route.kind == MixerMonitorPath.outputKind, let path = MixerMonitorPath(rawValue: route.index) {
            return "\(path.title) \(route.side == 0 ? "L" : "R")"
        }
        let id = StripID(kind: route.kind, index: route.index)
        let name = model.strips.first { $0.id == id }?.name ?? ""
        let title = name.isEmpty ? stripTag(id) : name
        return "\(title) \(route.side == 0 ? "L" : "R")"
    }

    private var showPage: some View {
        ShowPanel(model: model)
    }

    private var audioPage: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                ForEach(SetupTab.allCases, id: \.self) { tab in
                    Button(tab.rawValue) { setupTab = tab }
                        .buttonStyle(DeskButton(selected: setupTab == tab))
                        .accessibilityAddTraits(setupTab == tab ? .isSelected : [])
                }
            }
            .padding(.horizontal, 10)
            .padding(.top, 6)

            switch setupTab {
            case .audio: audioDevicePage
            case .surface: surfaceSetupPage
            case .monitor: monitorSetupPage
            case .remote: wingRemotePage
            case .midi: midiSetupPage
            }
        }
    }

    private var monitorSetupPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                DeskSection("Solo Monitor") {
                    Picker("Solo mode", selection: Binding(get: { model.soloMode }, set: { mode in
                        if mode == .inPlace && model.audioRunning { confirmingSoloInPlace = true }
                        else { model.setSoloMode(mode) }
                    })) {
                        ForEach(MixerSoloMode.allCases) { mode in Text(mode.title).tag(mode) }
                    }
                    .pickerStyle(.menu)
                    .confirmationDialog("Enable Solo in Place?", isPresented: $confirmingSoloInPlace, titleVisibility: .visible) {
                        Button("Enable Solo in Place") { model.setSoloMode(.inPlace) }
                    } message: {
                        Text("Solo can mute inputs in the House and monitor mixes. Solo Safe inputs remain audible.")
                    }
                    Picker("Solo bus", selection: Binding(get: { model.soloMonitorBus }, set: { model.setSoloMonitorBus($0) })) {
                        ForEach(MixerSoloBus.allCases) { bus in Text(bus.title).tag(bus) }
                    }
                    .pickerStyle(.segmented)
                    if model.soloMode == .live {
                        Text("In Live mode, each strip’s Solo Bus is set on its Home page.")
                            .font(.caption).foregroundStyle(Color.deskDim)
                    } else if model.soloMode == .inPlace {
                        Text("Solo in Place also mutes inputs in the mix unless they are soloed or Solo Safe.")
                            .font(.caption).foregroundStyle(Color.deskWarn)
                    }
                    Text("Selected monitor path: \(model.soloMonitorBus.listenPath.title)")
                        .font(.caption).foregroundStyle(Color.deskDim)
                    if model.outputChannels == 0 {
                        Text("Monitor outputs are unavailable in the UI preview.")
                            .font(.caption).foregroundStyle(Color.deskDim)
                    } else if !model.listenMonitorAvailable {
                        Text("Assign an unused USB output to the selected monitor path.")
                            .font(.caption).foregroundStyle(Color.deskDim)
                    }
                }
                ForEach(MixerMonitorPath.allCases) { path in monitorPathControls(path) }
            }
            .padding(10)
        }
    }

    private func monitorPathControls(_ path: MixerMonitorPath) -> some View {
        let output = model.monitorOutput(path)
        return DeskSection(path.title) {
            HStack(spacing: 12) {
                monitorPortMenu("Left", port: output.left, path: path, side: 0)
                monitorPortMenu("Right", port: output.right, path: path, side: 1)
            }
            DeskSlider("Monitor level", value: output.levelDb, range: -90...10, display: faderText(output.levelDb)) {
                model.setMonitorLevel($0 <= -90 ? -144 : $0, path: path)
            }
        }
    }

    private func monitorPortMenu(_ title: String, port: Int, path: MixerMonitorPath, side: Int) -> some View {
        let available = model.availableMonitorOutputs(path, side: side)
        return Picker(title, selection: Binding(get: { port }, set: { model.setMonitorOutput($0, path: path, side: side) })) {
            Text("Off").tag(0)
            ForEach(available, id: \.self) { output in Text("USB Output \(output)").tag(output) }
            if port > 0 && !available.contains(port) { Text("Saved Output \(port)").tag(port) }
        }
        .pickerStyle(.menu)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var midiSetupPage: some View {
        ScrollView {
            DeskSection("MIDI Output") {
                HStack {
                    Picker("Destination", selection: Binding.constant("None")) { Text("None").tag("None") }
                        .pickerStyle(.menu)
                    Spacer()
                    Button("Rescan") {}.buttonStyle(DeskButton())
                }
                .disabled(true)
                Text("MIDI is unavailable in the UI preview.")
                    .font(.callout).foregroundStyle(Color.deskDim)
            }
            .padding(12)
        }
    }

    private var surfaceSetupPage: some View {
        ScrollView {
            DeskSection("Fader Banks") {
                Picker("Fader shift step", selection: $faderShiftStep) {
                    ForEach([4, 8, 12], id: \.self) { Text("\($0)").tag($0) }
                }
                .pickerStyle(.segmented)
                .disabled(fullFaderPaging)
                Toggle("Full fader paging", isOn: $fullFaderPaging)
                Toggle("Select channel when moving a left-bank fader", isOn: $autoSelectLeftFaders)
                Toggle("Select channel when moving a center-bank fader", isOn: $autoSelectCenterFaders)
                Toggle("DCA spill on Select", isOn: $dcaSpillOnSelect)
                Picker("Select again", selection: $repeatSelect) {
                    ForEach(RepeatSelect.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                Toggle("Alternative SOF mode", isOn: $alternativeSOF)
                if alternativeSOF {
                    Text("Hold SELECT on a bus, main, or matrix to flip to that mix. Hold SOF FLIP to use the selected strip. Tap SOF FLIP to exit.")
                        .font(.callout).foregroundStyle(Color.deskDim)
                }
            }
            .padding(10)
        }
    }

    private var wingRemotePage: some View {
        ScrollView {
            DeskSection("WING Remote") {
                Toggle("Allow mixer control over the local network", isOn: .constant(false))
                    .disabled(true)
                Text("Remote connections are unavailable in the UI preview.")
                    .font(.callout).foregroundStyle(Color.deskDim)
            }
            .padding(12)
        }
    }

    private var audioDevicePage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                DeskSection("Audio Device") {
                    HStack(spacing: 12) {
                        Picker("Audio device", selection: Binding(get: { model.audioDevice }, set: model.setAudioDevice)) {
                            ForEach(MixerAudioDevice.allCases) { device in Text(device.title).tag(device) }
                        }
                        .pickerStyle(.segmented)
                        Button {} label: { Label("Start Audio", systemImage: "play.fill").fixedSize() }
                            .buttonStyle(DeskButton())
                            .disabled(true)
                    }

                    if model.audioDevice == .builtIn {
                        HStack(spacing: 14) {
                            Toggle("Speaker Monitor", isOn: .constant(false))
                            Button("Test Speakers") {}.buttonStyle(DeskButton())
                        }
                        .disabled(true)
                    }
                }
                DeskSection("Status") {
                    Text(model.audioStatus).foregroundStyle(Color.deskDim)
                }
                DeskSection("Buffer Size") {
                    Picker("Requested buffer", selection: Binding(get: { model.requestedBufferFrames }, set: model.setRequestedBufferFrames)) {
                        ForEach([64, 128, 256, 512], id: \.self) { frames in
                            Text("\(frames) samples").tag(frames)
                        }
                    }
                    .pickerStyle(.segmented)
                }
            }
            .frame(maxWidth: 800)
            .padding(22)
            .frame(maxWidth: .infinity)
        }
    }

}

private func stripTag(_ id: StripID, number: Int? = nil) -> String {
    let labels = ["CH", "AUX", "BUS", "MAIN", "MTX"]
    let label = labels.indices.contains(id.kind) ? labels[id.kind] : "CH"
    return "\(label) \(number ?? (id.kind == 0 ? id.index : id.index + 1))"
}

private func stripTag(_ strip: MixerStrip) -> String {
    stripTag(strip.id, number: strip.number)
}

private func stripTag(_ id: StripID, in strips: [MixerStrip]) -> String {
    strips.first { $0.id == id }.map(stripTag) ?? stripTag(id)
}

private func stripTitle(_ strip: MixerStrip) -> String {
    strip.name.isEmpty ? stripTag(strip) : "\(stripTag(strip)) · \(strip.name)"
}

private struct SurfaceKeyStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    var color: Color = .deskAccent
    var active = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .foregroundStyle(active ? color : Color.deskDim)
            .background(active ? color.opacity(0.17) : Color.deskControl, in: RoundedRectangle(cornerRadius: 5))
            .overlay { RoundedRectangle(cornerRadius: 5).strokeBorder(active ? color.opacity(0.60) : Color.deskLine, lineWidth: 1) }
            .contentShape(Rectangle())
            .opacity(!enabled ? 0.38 : configuration.isPressed ? 0.72 : 1)
    }
}

private struct SurfaceHoldKey: View {
    @Environment(\.isEnabled) private var enabled
    @Environment(\.scenePhase) private var scenePhase
    @State private var pressStarted: Date?
    let title: String
    let heldAction: String
    var color: Color = .deskAccent
    var active = false
    var symbol: String?
    let tap: () -> Void
    let hold: () -> Void

    init(_ title: String, heldAction: String, color: Color = .deskAccent, active: Bool = false, symbol: String? = nil,
         tap: @escaping () -> Void, hold: @escaping () -> Void) {
        self.title = title
        self.heldAction = heldAction
        self.color = color
        self.active = active
        self.symbol = symbol
        self.tap = tap
        self.hold = hold
    }

    var body: some View {
        VStack(spacing: 3) {
            if let symbol { Image(systemName: symbol).font(.system(size: 12, weight: .semibold)).accessibilityHidden(true) }
            Text(title)
        }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .foregroundStyle(active ? color : Color.deskDim)
            .background(active ? color.opacity(0.17) : Color.deskControl, in: RoundedRectangle(cornerRadius: 5))
            .overlay { RoundedRectangle(cornerRadius: 5).strokeBorder(active ? color.opacity(0.60) : Color.deskLine, lineWidth: 1) }
            .opacity(enabled ? 1 : 0.38)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { gesture in
                    if enabled && pressStarted == nil { pressStarted = gesture.time }
                }
                .onEnded { gesture in
                    defer { pressStarted = nil }
                    guard enabled, let started = pressStarted,
                          abs(gesture.translation.width) < 14, abs(gesture.translation.height) < 14 else { return }
                    if gesture.time.timeIntervalSince(started) >= 0.50 { hold() } else { tap() }
                })
            .onChange(of: scenePhase) { _ in pressStarted = nil }
            .accessibilityAddTraits(.isButton)
            .accessibilityAddTraits(active ? .isSelected : [])
            .accessibilityAction { if enabled { tap() } }
            .accessibilityAction(named: Text(heldAction)) { if enabled { hold() } }
    }
}

private struct DeskButton: ButtonStyle {
    var color: Color = .deskAccent
    var selected = false
    var horizontal: CGFloat = 12

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .lineLimit(1)
            .padding(.horizontal, horizontal)
            .frame(minHeight: 44)
            .foregroundStyle(selected ? color : Color.deskDim)
            .background(selected ? color.opacity(configuration.isPressed ? 0.27 : 0.16) : Color.deskControl,
                        in: RoundedRectangle(cornerRadius: 8))
            .overlay {
                RoundedRectangle(cornerRadius: 8).strokeBorder(selected ? color.opacity(0.48) : Color.deskLine, lineWidth: 1)
            }
            .opacity(configuration.isPressed ? 0.76 : 1)
    }
}

@MainActor
private struct ChannelTransferPanel: View {
    @ObservedObject var model: MixerModel
    let request: ChannelTransferRequest
    let onClose: () -> Void

    @State private var source: StripID
    @State private var destinations: Set<StripID>
    @State private var destinationKind: Int
    @State private var scopes: Set<ChannelTransferScope> = [.filter, .gate, .dynamics, .eq]
    @State private var confirming = false

    init(model: MixerModel, request: ChannelTransferRequest, onClose: @escaping () -> Void) {
        self.model = model
        self.request = request
        self.onClose = onClose
        _source = State(initialValue: request.strip)
        _destinations = State(initialValue: request.copiesChannel ? [] : [request.strip])
        _destinationKind = State(initialValue: request.strip.kind)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 8) {
                Text("\(destinations.count) selected").font(.subheadline.weight(.medium)).foregroundStyle(Color.deskDim)
                Spacer()
                Button("Cancel", action: onClose).buttonStyle(DeskButton(horizontal: 9))
                Button(request.copiesChannel ? "Copy" : "Initialize") { confirming = true }
                    .buttonStyle(DeskButton(color: request.copiesChannel ? .deskAccent : .deskWarn, selected: true, horizontal: 9))
                    .disabled(destinations.isEmpty || scopes.isEmpty)
            }
            .padding(.horizontal, 8)

            GeometryReader { area in
                HStack(alignment: .top, spacing: 8) {
                    scopePicker
                        .frame(width: min(255, max(140, area.size.width * 0.43)))
                    destinationPicker
                }
            }
        }
        .padding(6)
        .confirmationDialog(request.title, isPresented: $confirming, titleVisibility: .visible) {
            Button(request.copiesChannel ? "Apply Copy" : "Initialize Channels",
                   role: request.copiesChannel ? nil : .destructive, action: apply)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Apply \(scopes.count) selected settings groups to \(destinations.count) strips.")
        }
    }

    private var scopePicker: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text("Scope").font(.subheadline.bold())
                    Spacer(minLength: 1)
                    Button("None") { scopes.removeAll() }.buttonStyle(DeskButton(horizontal: 6))
                    Button("All") { scopes = Set(ChannelTransferScope.allCases) }.buttonStyle(DeskButton(horizontal: 6))
                }

                ForEach(ChannelTransferScope.allCases, id: \.self) { scope in
                    Toggle(scope.title, isOn: Binding(get: { scopes.contains(scope) }, set: { enabled in
                        if enabled { scopes.insert(scope) } else { scopes.remove(scope) }
                    }))
                    .font(.subheadline)
                    .frame(minHeight: 34)
                }
            }
            .padding(6)
        }
    }

    private var destinationPicker: some View {
        VStack(alignment: .leading, spacing: 4) {
            if request.copiesChannel {
                Menu {
                    ForEach(model.strips) { strip in
                        Button(stripTitle(strip)) { source = strip.id; destinations.remove(strip.id) }
                    }
                } label: {
                    Label("From \(model.strips.first { $0.id == source }.map(stripTitle) ?? stripTag(source))", systemImage: "chevron.down")
                        .font(.subheadline.bold())
                        .lineLimit(1)
                        .frame(minHeight: 32)
                }
            }

            let families = ["Channels", "Aux", "Buses", "Mains", "Matrices"]
            Picker("Destination type", selection: $destinationKind) {
                ForEach(families.indices, id: \.self) { Text(families[$0]).tag($0) }
            }
            .pickerStyle(.segmented)

            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 99), spacing: 5)], spacing: 5) {
                    ForEach(model.strips.filter { $0.id.kind == destinationKind }) { strip in
                        let checked = destinations.contains(strip.id)
                        Button {
                            if checked { destinations.remove(strip.id) } else { destinations.insert(strip.id) }
                        } label: {
                            Text(stripTitle(strip))
                                .font(.system(size: 11, weight: .semibold))
                                .lineLimit(2)
                                .frame(maxWidth: .infinity, minHeight: 35)
                        }
                        .buttonStyle(SurfaceKeyStyle(active: checked))
                        .frame(height: 38)
                        .disabled(request.copiesChannel && source == strip.id)
                        .accessibilityAddTraits(checked ? .isSelected : [])
                    }
                }
                .padding(2)
            }
        }
        .padding(6)
    }

    private func apply() {
        let count = request.copiesChannel
            ? model.copyChannel(source, to: destinations, scopes: scopes)
            : model.initializeChannels(destinations, scopes: scopes)
        guard count > 0 else {
            model.notice = "No available channels changed."
            return
        }
        onClose()
    }
}

@MainActor
private struct SurfaceLayerConfigPanel: View {
    @ObservedObject var model: MixerModel
    let section: Int
    let layer: SurfaceLayer
    let selectedStrip: StripID?

    @State private var name = ""
    @State private var restoring = false
    @State private var clearing = false
    @State private var midiAssignmentSlot: Int?
    @State private var midiChannel = 0
    @State private var midiController = 0

    private var assignable: Bool { layer.id != "gigxer-mix-outputs" && layer.id != "spill" }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                if assignable {
                    HStack(spacing: 8) {
                        if layer.isUser {
                            TextField("Layer name", text: $name)
                                .textFieldStyle(.roundedBorder)
                                .onSubmit(rename)
                            Button("Rename", action: rename)
                                .buttonStyle(DeskButton(horizontal: 8))
                                .disabled(name == layer.title || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        } else {
                            Text(layer.title).font(.headline)
                        }
                        Spacer(minLength: 0)
                        if !layer.slots.isEmpty {
                            Button("Clear") { clearing = true }.buttonStyle(DeskButton(horizontal: 8))
                        }
                        if layer.hasFactoryOverride {
                            Button("Restore Factory") { restoring = true }
                                .buttonStyle(DeskButton(color: .deskWarn, selected: true, horizontal: 8))
                        }
                    }

                    ForEach(0..<min(model.surfaceLayerSlotLimit, max(1, layer.slots.count + 1)), id: \.self) { index in
                        slotRow(index)
                    }
                } else if layer.id == "spill" {
                    Text("Exit Spill to edit the bank’s saved layer.")
                        .font(.callout).foregroundStyle(Color.deskDim)
                } else {
                    Text("House / Stage follows the USB output patch. To assign your own faders, choose USER 1 or USER 2.")
                        .font(.callout).foregroundStyle(Color.deskDim)
                        .padding(.top, 5)
                }
            }
            .padding(10)
        }
        .onAppear { name = layer.title }
        .onChange(of: layer.title) { name = $0 }
        .confirmationDialog("Restore the factory bank?", isPresented: $restoring, titleVisibility: .visible) {
            Button("Restore Factory", role: .destructive) {
                report(model.restoreSurfaceLayer(section: section, layerID: layer.id))
            }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog("Clear all faders in this layer?", isPresented: $clearing, titleVisibility: .visible) {
            Button("Clear Layer", role: .destructive) { report(model.clearSurfaceLayer(section: section, layerID: layer.id)) }
            Button("Cancel", role: .cancel) {}
        }
        .sheet(isPresented: Binding(get: { midiAssignmentSlot != nil }, set: { if !$0 { midiAssignmentSlot = nil } })) {
            if let index = midiAssignmentSlot { midiAssignmentPicker(index) }
        }
    }

    private func slotRow(_ index: Int) -> some View {
        let current = layer.slots.indices.contains(index) ? layer.slots[index] : .empty
        return HStack(spacing: 7) {
            Text("\(index + 1)")
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(Color.deskDim)
                .frame(width: 28, alignment: .leading)

            Text(title(current)).font(.subheadline.weight(.medium)).lineLimit(1)
            Spacer(minLength: 2)

            Button { move(index, to: index - 1) } label: { Image(systemName: "chevron.up").frame(width: 30, height: 32) }
                .buttonStyle(SurfaceKeyStyle()).frame(width: 33, height: 34)
                .disabled(index == 0 || !layer.slots.indices.contains(index))
                .accessibilityLabel("Move slot \(index + 1) up")
            Button { move(index, to: index + 1) } label: { Image(systemName: "chevron.down").frame(width: 30, height: 32) }
                .buttonStyle(SurfaceKeyStyle()).frame(width: 33, height: 34)
                .disabled(!layer.slots.indices.contains(index) || index + 1 >= model.surfaceLayerSlotLimit)
                .accessibilityLabel("Move slot \(index + 1) down")
            assignmentMenu(index, current: current)
        }
        .padding(.horizontal, 6)
        .background(Color.deskControl.opacity(0.65), in: RoundedRectangle(cornerRadius: 6))
    }

    private func assignmentMenu(_ index: Int, current: SurfaceFader) -> some View {
        Menu {
            let families = ["Channels", "Aux", "Buses", "Mains", "Matrices"]
            ForEach(families.indices, id: \.self) { kind in
                Menu(families[kind]) {
                    ForEach(model.strips.filter { $0.id.kind == kind }) { strip in
                        Button(stripTitle(strip)) { assign(.strip(strip.id), to: index) }
                    }
                }
            }
            Menu("DCAs") {
                ForEach(model.groups.filter { $0.id.kind == 0 }) { group in
                    Button(groupTag(group.id) + " " + group.name) { assign(.dca(group.id.index), to: index) }
                }
            }
            Menu("Sends") {
                let mixes = model.strips.filter { (2...4).contains($0.id.kind) }
                if let selectedStrip {
                    Menu("From \(stripTag(selectedStrip, in: model.strips))") {
                        ForEach(mixes.filter { model.send(for: selectedStrip, to: $0.id) != nil }) { destination in
                            Button(stripTitle(destination)) {
                                assign(.send(source: selectedStrip, destination: destination.id, useDestinationCustomization: false), to: index)
                            }
                        }
                    }
                }
                Menu("Follow Selected Channel") {
                    ForEach(mixes) { destination in
                        Button(stripTitle(destination)) {
                            assign(.selectedSend(destination: destination.id, useDestinationCustomization: true), to: index)
                        }
                    }
                }
            }
            Menu("FX Parameters") {
                ForEach(model.fxSlots.filter { $0.model != 0 }) { slot in
                    Menu("FX \(slot.id + 1) · \(slot.name)") {
                        ForEach(model.fxParameters(slot: slot.id)) { parameter in
                            Button(parameter.name) { assign(.fxParameter(slot: slot.id, parameter: parameter.id), to: index) }
                        }
                    }
                }
            }
            Button("MIDI CC…") {
                if case let .midi(channel, cc) = current {
                    midiChannel = channel
                    midiController = cc
                } else {
                    midiChannel = 0
                    midiController = 0
                }
                midiAssignmentSlot = index
            }
            if current != .empty {
                Button("Clear Slot", role: .destructive) { assign(.empty, to: index) }
            }
        } label: {
            Label("Assign", systemImage: "chevron.down")
                .font(.caption.bold())
                .frame(minHeight: 38)
                .padding(.horizontal, 7)
        }
        .accessibilityLabel("Assign fader slot \(index + 1)")
    }

    private func midiAssignmentPicker(_ index: Int) -> some View {
        NavigationStack {
            HStack(alignment: .top, spacing: 20) {
                VStack {
                    Text("MIDI Channel")
                    Picker("MIDI Channel", selection: $midiChannel) {
                        ForEach(0..<16) { channel in Text(String(channel + 1)).tag(channel) }
                    }
                    .pickerStyle(.wheel)
                }
                VStack {
                    Text("Controller")
                    Picker("Controller", selection: $midiController) {
                        ForEach(0..<128) { cc in Text("CC \(cc)").tag(cc) }
                    }
                    .pickerStyle(.wheel)
                }
            }
            .padding()
            .navigationTitle("MIDI CC · Slot \(index + 1)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { midiAssignmentSlot = nil }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Assign") {
                        midiAssignmentSlot = nil
                        if layer.slots.indices.contains(index), layer.slots[index] == .midi(channel: midiChannel, cc: midiController) {
                            return
                        }
                        assign(.midi(channel: midiChannel, cc: midiController), to: index)
                    }
                }
            }
        }
    }

    private func title(_ fader: SurfaceFader) -> String {
        switch fader {
        case let .strip(id): return model.strips.first { $0.id == id }.map(stripTitle) ?? stripTag(id)
        case let .dca(index): return "DCA \(index + 1)"
        case let .send(source, destination, _): return "\(stripTag(source, in: model.strips)) → \(stripTag(destination, in: model.strips))"
        case let .selectedSend(destination, _): return "Selected → \(stripTag(destination, in: model.strips))"
        case let .fxParameter(slot, parameter): return "FX \(slot + 1) · Parameter \(parameter + 1)"
        case let .midi(channel, cc): return "MIDI \(channel + 1) · CC \(cc)"
        case .empty: return "Empty"
        }
    }

    private func assign(_ fader: SurfaceFader, to index: Int) {
        report(model.setSurfaceLayerSlot(section: section, layerID: layer.id, slot: index, fader: fader))
    }

    private func move(_ index: Int, to next: Int) {
        report(model.swapSurfaceLayerSlots(section: section, layerID: layer.id, first: index, second: next))
    }

    private func rename() {
        report(model.renameSurfaceLayer(section: section, layerID: layer.id, name: name))
    }

    private func report(_ succeeded: Bool) {
        if !succeeded { model.notice = "The layer could not be changed." }
    }
}

private struct DeskSection<Content: View>: View {
    let title: String
    let content: Content

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !title.isEmpty { Text(title).font(.headline).accessibilityAddTraits(.isHeader) }
            content
        }
        .padding(15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.deskPanel, in: RoundedRectangle(cornerRadius: 12))
        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Color.deskLine, lineWidth: 1) }
    }
}

private struct StripMeterReading {
    let left: Double
    let right: Double
    let reduction: Double
    let gateActive: Bool
}

private struct StripCard<MenuContent: View>: View {
    let label: String
    let name: String
    var sourceBadge: String?
    let focused: Bool
    let accent: Color
    let labelTint: Color
    let value: Double?
    let meter: StripMeterReading?
    let status: String?
    let isMaster: Bool
    let muteLabel: String
    let muteOn: Bool
    var inheritedMute = false
    let soloOn: Bool
    let onOpen: () -> Void
    let onSelect: () -> Void
    var onHoldSelect: (() -> Void)?
    let onFader: (Double) -> Void
    let onMute: (() -> Void)?
    let onSolo: (() -> Void)?
    @ViewBuilder let menuContent: () -> MenuContent

    var body: some View {
        VStack(spacing: 4) {
            Button(action: onOpen) {
                VStack(spacing: 3) {
                    Text(label)
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundStyle(labelTint)
                    if name != label {
                        Text(name)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(Color.deskText)
                            .multilineTextAlignment(.center)
                            .lineLimit(sourceBadge == nil ? 3 : 2)
                            .minimumScaleFactor(0.82)
                    }
                    if let sourceBadge {
                        Text(sourceBadge)
                            .font(.system(size: 8, weight: .medium, design: .monospaced))
                            .foregroundStyle(Color.deskDim)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                }
                .padding(.horizontal, 1)
                .frame(maxWidth: .infinity)
                .frame(height: FaderPanelMetrics.namePlateHeight)
                .background(labelTint.opacity(focused || isMaster ? 0.22 : 0.13),
                            in: RoundedRectangle(cornerRadius: 7))
                .overlay(alignment: .top) {
                    Capsule().fill(labelTint.opacity(0.85)).frame(height: 2).padding(.horizontal, 5).padding(.top, 3)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .contextMenu { menuContent() }
            .accessibilityHint("Open the strip controls")

            if let onHoldSelect {
                SurfaceHoldKey("SELECT", heldAction: "Flip to this mix", color: .deskSelect, active: focused,
                               tap: onSelect, hold: onHoldSelect)
                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                    .frame(height: 30)
                    .accessibilityLabel("\(name) SELECT")
            } else {
                cardKey("SELECT", on: focused, color: .deskSelect, action: onSelect)
            }
            cardKey(status ?? "SOLO", on: status == nil ? soloOn : status == "TAP", color: status == nil ? .deskWarn : accent, action: onSolo)
            Group {
                if let meter {
                    VStack(spacing: 2) {
                        Text("DYN").foregroundStyle(meter.reduction > 0.2 ? Color.deskWarn : Color.deskDim.opacity(0.5))
                        HStack(spacing: 3) {
                            MeterPair(left: meter.left, right: meter.right, padding: 0)
                            GeometryReader { area in
                                let amount = min(1, meter.reduction / 24)
                                Capsule().fill(Color.desk).overlay(alignment: .top) {
                                    Capsule().fill(Color.deskWarn).frame(height: area.size.height * amount)
                                }
                            }
                            .frame(width: 3)
                        }
                        Text("GATE").foregroundStyle(meter.gateActive ? Color.deskSend : Color.deskDim.opacity(0.5))
                    }
                    .font(.system(size: 6, weight: .bold, design: .monospaced))
                    .accessibilityLabel("\(name) meter")
                    .accessibilityValue("\(max(meter.left, meter.right).formatted(.number.precision(.fractionLength(1)))) dBFS, \(meter.reduction.formatted(.number.precision(.fractionLength(1)))) dB gain reduction")
                } else {
                    Color.clear.accessibilityHidden(true)
                }
            }
            .frame(height: 46)
            cardKey(muteLabel, on: muteOn || inheritedMute,
                    color: inheritedMute && !muteOn ? .deskWarn : .deskMute, action: onMute)

            VerticalFader(value: value ?? -144, color: accent, title: name, change: onFader)
                .frame(maxWidth: .infinity, minHeight: 40, maxHeight: .infinity)
                .disabled(value == nil)
                .opacity(value == nil ? 0.25 : 1)
                .accessibilityHidden(value == nil)

            Text(value.map(faderText) ?? (status == "GROUP" ? "Linked" : "—"))
                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.72)
                .foregroundStyle(value == nil ? Color.deskDim : accent)
                .frame(maxWidth: .infinity, minHeight: 22)
                .background(Color.desk, in: RoundedRectangle(cornerRadius: 6))
                .accessibilityHidden(value != nil)
        }
        .padding(2)
        .frame(maxHeight: .infinity)
        .background(isMaster ? accent.opacity(0.08) : Color.deskPanel, in: RoundedRectangle(cornerRadius: 10))
        .overlay {
            RoundedRectangle(cornerRadius: 10).strokeBorder(focused || isMaster ? accent.opacity(0.55) : Color.deskLine, lineWidth: 1)
        }
    }

    private func cardKey(_ title: String, on: Bool, color: Color, action: (() -> Void)?) -> some View {
        Button(action: action ?? {}) {
            Text(title)
                .font(.system(size: 8, weight: .bold, design: .monospaced))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, minHeight: 30)
                .foregroundStyle(on ? color : Color.deskDim)
                .background(on ? color.opacity(0.19) : Color.deskControl, in: RoundedRectangle(cornerRadius: 6))
                .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(on ? color.opacity(0.5) : Color.deskLine, lineWidth: 1) }
        }
        .buttonStyle(.plain)
        .disabled(action == nil)
        .opacity(action == nil ? 0.65 : 1)
        .accessibilityLabel("\(name) \(title)")
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

private func faderText(_ db: Double) -> String {
    guard db.isFinite, db > -144 else { return "−∞" }
    return db.formatted(.number.precision(.fractionLength(1)).sign(strategy: .always(includingZero: false))) + " dB"
}

private struct VerticalFader: View {
    let value: Double
    let color: Color
    let title: String
    var linear = false
    var displayValue: String?
    let change: (Double) -> Void
    @State private var dragStart: Double?

    // Same fader positions as livedaw-dsp's fader law. Zero travel is silence.
    private static let stops: [(db: Double, travel: Double)] = [
        (-90, 0), (-60, 0.0625), (-30, 0.25), (-10, 0.50), (10, 1)
    ]

    private func position(for db: Double) -> Double {
        if linear { return db.isFinite ? max(0, min(1, db)) : 0 }
        let x = db.isFinite ? db : -90
        for (a, b) in zip(Self.stops, Self.stops.dropFirst()) where x <= b.db {
            return a.travel + max(0, x - a.db) / (b.db - a.db) * (b.travel - a.travel)
        }
        return 1
    }

    private func decibels(at travel: Double) -> Double {
        let x = max(0, min(1, travel))
        if linear { return x }
        if x == 0 { return -144 }
        for (a, b) in zip(Self.stops, Self.stops.dropFirst()) where x <= b.travel {
            return a.db + (x - a.travel) / (b.travel - a.travel) * (b.db - a.db)
        }
        return 10
    }

    var body: some View {
        GeometryReader { geometry in
            let height = max(1, geometry.size.height - 24)
            let x = geometry.size.width / 2 + 3
            ZStack(alignment: .topLeading) {
                Capsule().fill(Color.desk).frame(width: 7, height: height)
                    .position(x: x, y: geometry.size.height / 2)
                if !linear {
                    ForEach([10, 0, -10, -20, -40, -60], id: \.self) { db in
                        HStack(spacing: 2) {
                            Text("\(db)").font(.system(size: 7, weight: .medium, design: .monospaced))
                            Capsule().fill(db == 0 ? Color.deskDim : Color.deskLine).frame(width: db == 0 ? 5 : 3, height: 1)
                        }
                        .foregroundStyle(Color.deskDim)
                        .frame(width: 19, alignment: .trailing)
                        .position(x: x - 13, y: 12 + height * (1 - position(for: Double(db))))
                    }
                }
                RoundedRectangle(cornerRadius: 5)
                    .fill(Color.deskControl)
                    .overlay { RoundedRectangle(cornerRadius: 5).strokeBorder(color, lineWidth: 1.5) }
                    .overlay { Capsule().fill(color).frame(width: 15, height: 2) }
                    .shadow(color: .black.opacity(0.4), radius: 3, y: 2)
                    .frame(width: min(32, max(14, geometry.size.width - 8)), height: 22)
                    .position(x: x, y: 12 + height * (1 - position(for: value)))
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { event in
                    if dragStart == nil { dragStart = position(for: value) }
                    guard abs(event.translation.height) > 0.25, let dragStart else { return }
                    change(decibels(at: dragStart - event.translation.height / height))
                }
                .onEnded { _ in dragStart = nil })
            .simultaneousGesture(TapGesture(count: 2).onEnded { if !linear { change(0) } })
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title) fader")
        .accessibilityValue(displayValue ?? faderText(value))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: change(linear ? min(1, position(for: value) + 0.02) : min(10, max(-90, value.isFinite ? value : -144) + 1))
            case .decrement: change(linear ? max(0, position(for: value) - 0.02) : value <= -89 || !value.isFinite ? -144 : value - 1)
            @unknown default: break
            }
        }
    }
}

private struct MeterPair: View {
    let left: Double
    let right: Double
    var padding: CGFloat = 12

    var body: some View {
        HStack(spacing: 2) {
            meter(left)
            meter(right)
        }
        .padding(.vertical, padding)
    }

    private func meter(_ db: Double) -> some View {
        let value = db.isFinite ? db : -60
        let level = max(0, min(1, (value + 60) / 60))
        let tint: Color = value >= -0.1 ? .deskMute : (value >= -12 ? .deskWarn : .deskAccent)
        return GeometryReader { geometry in
            ZStack(alignment: .bottom) {
                Capsule().fill(Color.desk)
                Capsule().fill(tint).frame(height: geometry.size.height * level)
            }
        }
        .frame(width: 4)
    }
}

@MainActor
private struct ChannelEditor: View {
    @ObservedObject var model: MixerModel
    @Environment(\.registerFineAdjustment) private var registerFineAdjustment
    let strip: MixerStrip
    var initialInsert: Bool?
    let displayOnly: Bool
    let onShowSends: (StripID) -> Void
    let onOpenEffect: (Int) -> Void
    let onSpillEffect: (Int) -> Void
    let onContextEffect: (Int?) -> Void
    let onOpenMonitorSetup: () -> Void
    @State private var draftName = ""
    @State private var overviewTab = OverviewTab.overview
    @State private var draftTags = ""
    @State private var savedTags = ""
    @State private var section: Section = .overview
    @State private var sendKind: SendKind = .mains
    @State private var editingAltInput = false
    @State private var crossoverExpanded = false
    @State private var showingTapEq = false
    @State private var selectedEQBandID = "l"
    @State private var editingPostInsert = false
    @State private var confirmingFxReset = false
    @State private var choosingEffect = false

    private var hasInput: Bool { strip.id.kind <= 1 }

    private enum Section: String, CaseIterable, Identifiable {
        case overview = "Overview", input = "Input", filter = "Filter", gate = "Gate", eq = "EQ"
        case dynamics = "Dynamics", inserts = "Inserts", delay = "Delay", sends = "Sends"

        var id: Self { self }

        var processorBlock: Int? {
            switch self {
            case .gate: 0
            case .eq: 1
            case .dynamics: 2
            default: nil
            }
        }
    }

    private enum OverviewTab: String, CaseIterable, Identifiable {
        case overview = "Overview", color = "Color", name = "Name", tags = "Tags"

        var id: Self { self }
    }

    private enum BlockTab: Hashable {
        case section(Section)
        case insert(post: Bool)

        var title: String {
            switch self {
            case .insert(false): "Insert 1"
            case .insert(true): "Insert 2"
            case .section(.overview): "Home"
            case .section(let section): section.rawValue
            }
        }

        var symbol: String {
            switch self {
            case .insert, .section(.inserts): "waveform.path.badge.plus"
            case .section(.overview): "house"
            case .section(.input): "arrow.down.to.line"
            case .section(.filter): "line.3.horizontal.decrease"
            case .section(.gate): "waveform"
            case .section(.eq): "waveform.path"
            case .section(.dynamics): "dial.medium"
            case .section(.delay): "clock"
            case .section(.sends): "arrow.triangle.branch"
            }
        }
    }

    private enum SendKind: Int, CaseIterable, Identifiable {
        case mains = 3, buses = 2, matrices = 4

        var id: Self { self }

        var title: String {
            switch self {
            case .mains: "Mains"
            case .buses: "Buses"
            case .matrices: "Matrices"
            }
        }
    }

    private var sections: [Section] {
        Section.allCases.filter { item in
            switch item {
            case .input: hasInput
            case .filter, .gate: strip.id.kind == 0
            case .sends: strip.id.kind < 4
            default: true
            }
        }
    }

    private var blockTabs: [BlockTab] {
        var tabs: [BlockTab] = [.section(.overview)]
        if hasInput { tabs.append(.section(.input)) }
        if strip.id.kind == 0 {
            tabs.append(.section(.filter))
            let orders = model.channelProcessingOrders
            let order = orders.indices.contains(strip.processOrder)
                ? orders[strip.processOrder] : ["Gate", "EQ", "Dynamics", "Insert 1"]
            for block in order {
                switch block {
                case "Gate": tabs.append(.section(.gate))
                case "EQ": tabs.append(.section(.eq))
                case "Dynamics": tabs.append(.section(.dynamics))
                case "Insert 1": tabs.append(.insert(post: false))
                default: break
                }
            }
        } else if hasInput {
            tabs += [.section(.eq), .section(.dynamics), .insert(post: false)]
        } else {
            tabs += [.section(.dynamics), .insert(post: false), .section(.eq)]
        }
        if model.insert(for: strip.id, post: true) != nil { tabs.append(.insert(post: true)) }
        if strip.id.kind != 1 { tabs.append(.section(.delay)) }
        if sections.contains(.sends) { tabs.append(.section(.sends)) }
        return tabs
    }

    private var activeBlock: BlockTab {
        section == .inserts ? .insert(post: editingPostInsert) : .section(section)
    }

    private func openBlock(_ block: BlockTab) {
        switch block {
        case .section(let section):
            self.section = section
            if section == .overview { overviewTab = .overview }
        case .insert(let post):
            editingPostInsert = post
            section = .inserts
        }
    }

    var body: some View {
        GeometryReader { geometry in
            let parameters = section.processorBlock.map { model.processorParameters(strip.id, block: $0) } ?? []
            let band = section == .eq ? selectedBand(in: eqBands(parameters)) : nil
            let controls = quickParameters(band?.parameters ?? parameters).prefix(6)
            let railHeight = geometry.size.height - (controls.isEmpty ? 0 : 51)
            let tabs = blockTabs
            let rows = max(1, tabs.count)
            let tabHeight = max(29, min(44, (railHeight - 10 - CGFloat(rows - 1) * 3) / CGFloat(rows)))
            VStack(alignment: .leading, spacing: 5) {
                if geometry.size.width >= 350 {
                    HStack(alignment: .top, spacing: 10) {
                        ScrollView(.vertical) {
                            VStack(spacing: 3) {
                                ForEach(tabs, id: \.self) { railTab($0, height: tabHeight) }
                            }
                            .padding(4)
                        }
                        .scrollIndicators(.visible)
                        .frame(width: 83)
                        .frame(maxHeight: .infinity)
                        .background(Color.deskPanel, in: RoundedRectangle(cornerRadius: 9))
                        .overlay { RoundedRectangle(cornerRadius: 9).strokeBorder(Color.deskLine, lineWidth: 1) }

                        sectionScroll(parameters)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        ScrollView(.horizontal) {
                            HStack(spacing: 5) {
                                ForEach(tabs, id: \.self) { item in
                                    Button(item.title) { openBlock(item) }
                                        .buttonStyle(DeskButton(selected: item == activeBlock, horizontal: 12))
                                        .accessibilityAddTraits(item == activeBlock ? .isSelected : [])
                                }
                            }
                        }
                        .scrollIndicators(.visible)

                        sectionScroll(parameters)
                    }
                }

                if !controls.isEmpty {
                    ScrollView(.horizontal) {
                        HStack(spacing: 5) {
                            ForEach(controls) { control in
                                ChannelQuickControl(control: control)
                                    .frame(width: min(132, max(85, (geometry.size.width - 25) / 6)))
                            }
                        }
                    }
                    .scrollIndicators(.visible)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .onAppear {
            draftName = strip.name
            if let initialInsert {
                section = .inserts
                editingPostInsert = initialInsert
            }
            refreshTags()
            onContextEffect(contextualEffect)
        }
        .onChange(of: strip.name) { name in draftName = name }
        .onChange(of: model.revision) { _ in refreshTags() }
        .onChange(of: section) { _ in registerFineAdjustment(nil) }
        .onChange(of: selectedEQBandID) { _ in registerFineAdjustment(nil) }
        .onChange(of: editingPostInsert) { _ in registerFineAdjustment(nil) }
        .onChange(of: contextualEffect) { id in onContextEffect(id) }
        .onDisappear { onContextEffect(nil) }
    }

    private func railTab(_ item: BlockTab, height: CGFloat) -> some View {
        let active = item == activeBlock
        return Button { openBlock(item) } label: {
            HStack(spacing: 4) {
                Image(systemName: item.symbol)
                    .font(.system(size: 10, weight: .semibold))
                    .frame(width: 13)
                    .accessibilityHidden(true)
                Text(item.title)
                    .font(.system(size: 10, weight: active ? .bold : .semibold))
                    .minimumScaleFactor(0.85)
                    .lineLimit(1)
            }
            .foregroundStyle(active ? Color.deskAccent : Color.deskDim)
            .padding(.horizontal, 5)
            .frame(maxWidth: .infinity, minHeight: height, alignment: .leading)
            .background(active ? Color.deskAccent.opacity(0.16) : Color.deskControl.opacity(0.75),
                        in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    private func sectionScroll(_ parameters: [MixerParameter]) -> some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading) {
                switch section {
                case .overview: overviewSection
                case .input: inputSection
                case .filter: filterSection
                case .gate, .eq, .dynamics:
                    if let block = section.processorBlock {
                        processorSection(block: block, title: section.rawValue, parameters: parameters)
                    }
                case .inserts: insertSection
                case .delay: DeskSection("Delay") { delayControls }
                case .sends: sendsSection
                }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .padding(.bottom, 3)
        }
        .scrollIndicators(.visible)
        .id(activeBlock)
    }

    private func quickParameters(_ parameters: [MixerParameter]) -> [ChannelQuickParameter] {
        let id = strip.id
        let trim = ChannelQuickParameter(id: "trim", title: "Trim", text: faderText(strip.trim), position: (strip.trim + 18) / 36) {
            model.setTrim(id, $0 * 36 - 18)
        }
        switch section {
        case .overview:
            var controls: [ChannelQuickParameter] = []
            let pan = ChannelQuickParameter(id: "pan", title: "Pan", text: panText(strip.pan),
                                            position: (strip.pan + 100) / 200) {
                model.setPan(id, $0 * 200 - 100)
            }
            let level = ChannelQuickParameter(id: "fader", title: "Fader", text: faderText(strip.fader),
                                              position: (strip.fader + 90) / 100) {
                model.setFader(id, $0 == 0 ? -144 : $0 * 100 - 90)
            }
            if displayOnly { controls += [level, pan] }
            let source = strip.activeInput
            if hasInput, let gain = model.inputSourceGain(source) {
                let range = gain.range.upperBound - gain.range.lowerBound
                if range > 0 {
                    controls.append(ChannelQuickParameter(id: "source-gain", title: "Source Gain",
                                                          text: faderText(gain.value),
                                                          position: (gain.value - gain.range.lowerBound) / range) {
                        model.setInputSourceGain(source, gain.range.lowerBound + $0 * range)
                    })
                }
            }
            if hasInput { controls.append(trim) }
            if strip.stereo {
                controls.append(ChannelQuickParameter(id: "width", title: "Width", text: percentText(strip.width),
                                                      position: (strip.width + 150) / 300) {
                    model.setWidth(id, $0 * 300 - 150)
                })
            }
            if !displayOnly { controls += [pan, level] }
            return controls
        case .input:
            return [trim]
        case .filter:
            guard strip.lowCut else { return [] }
            return [ChannelQuickParameter(id: "high-pass", title: "High-pass", text: "\(Int(strip.lowCutHz.rounded())) Hz",
                                          position: log(max(20, strip.lowCutHz) / 20) / log(100)) {
                model.setLowCut(id, on: strip.lowCut, hz: 20 * pow(100, $0))
            }]
        case .gate, .eq, .dynamics:
            guard let block = section.processorBlock else { return [] }
            if block == 2 && crossoverExpanded {
                return crossoverParameters(model.crossover(id))
            }
            return parameters.filter { $0.min != $0.max || $0.choices.count > 1 }.map { parameter in
                ChannelQuickParameter(id: "\(block)-\(parameter.id)", title: parameter.name,
                                      text: parameter.valueText.isEmpty ? parameter.value.formatted(.number.precision(.fractionLength(1))) : parameter.valueText,
                                      position: parameter.position, choices: parameter.choices) {
                    model.setParameterPosition(id, block: block, parameter: parameter.id, position: $0)
                }
            }
        case .inserts:
            guard let slot = selectedInsertEffect, slot.model > 1 else { return [] }
            return model.fxParameters(slot: slot.id).filter { $0.min != $0.max || $0.choices.count > 1 }.map { parameter in
                ChannelQuickParameter(id: "fx-\(slot.id)-\(slot.model)-\(parameter.id)", title: parameter.name,
                                      text: parameter.valueText.isEmpty ? parameter.value.formatted(.number.precision(.fractionLength(1))) : parameter.valueText,
                                      position: parameter.position, choices: parameter.choices) {
                    model.setFXParameterPosition(slot: slot.id, parameter: parameter.id, position: $0)
                }
            }
        case .delay, .sends:
            return []
        }
    }

    private var overviewSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            overviewTabs
            switch overviewTab {
            case .overview:
                overviewShortcuts
                overviewPanels
            case .color:
                colorEditor
            case .name:
                DeskSection("Channel name") {
                    HStack(spacing: 12) {
                        TextField("Channel name", text: $draftName)
                            .textFieldStyle(.roundedBorder)
                            .submitLabel(.done)
                            .onSubmit(rename)
                            .accessibilityLabel("Channel name")
                        Button("Rename", action: rename)
                            .buttonStyle(DeskButton())
                            .disabled(draftName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || draftName == strip.name)
                    }
                }
            case .tags:
                tagEditor
            }
        }
    }

    private var overviewTabs: some View {
        HStack(spacing: 6) {
            ScrollView(.horizontal) {
                HStack(spacing: 4) {
                    ForEach(OverviewTab.allCases) { tab in
                        Button(tab.rawValue) {
                            if tab == .tags && overviewTab != .tags { draftTags = savedTags }
                            overviewTab = tab
                        }
                        .buttonStyle(DeskButton(selected: tab == overviewTab, horizontal: 10))
                        .accessibilityAddTraits(tab == overviewTab ? .isSelected : [])
                    }
                }
            }
            .scrollIndicators(.visible)

            Toggle("Recall Safe", isOn: Binding(get: { strip.recallSafe }, set: {
                model.setRecallSafe(strip.id, $0)
            }))
            .font(.caption.weight(.semibold))
            .fixedSize()
            .accessibilityHint("Keep this channel’s settings during scene recalls")
        }
    }

    private var overviewPanels: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 8) {
                VStack(spacing: 8) {
                    HStack(alignment: .top, spacing: 8) {
                        overviewInput
                        if sections.contains(.filter) { overviewFilter.frame(width: 135) }
                    }
                    HStack(alignment: .top, spacing: 8) {
                        overviewEQ
                        overviewMain.frame(width: 135)
                    }
                }
                .frame(minWidth: 350)

                overviewLevel.frame(width: 146)
            }

            VStack(spacing: 8) {
                overviewInput
                if sections.contains(.filter) { overviewFilter }
                overviewLevel
                overviewEQ
                overviewMain
            }
        }
    }

    private var overviewInput: some View {
        DeskSection("") {
            if hasInput {
                overviewHeader("Input", block: .section(.input))
                Label(inputSummary, systemImage: "arrow.down.to.line")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.deskAccent)
                    .lineLimit(1)
            } else {
                overviewHeader("Signal", block: sections.contains(.sends) ? .section(.sends) : nil)
            }

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    if let gain = overviewGain { gain.frame(minWidth: 80) }
                    overviewTrim.frame(minWidth: 80)
                }
                VStack(spacing: 8) {
                    if let gain = overviewGain { gain }
                    overviewTrim
                }
            }
        }
    }

    private var overviewGain: DeskSlider? {
        guard hasInput, let gain = model.inputSourceGain(strip.activeInput) else { return nil }
        let source = strip.activeInput
        return DeskSlider("Gain", value: gain.value, range: gain.range, display: faderText(gain.value)) {
            model.setInputSourceGain(source, $0)
        }
    }

    private var overviewTrim: some View {
        DeskSlider("Trim", value: strip.trim, range: -18...18, display: faderText(strip.trim)) {
            model.setTrim(strip.id, $0)
        }
    }

    private var overviewFilter: some View {
        DeskSection("") {
            overviewHeader("Filter", block: .section(.filter))
            VStack(alignment: .leading, spacing: 6) {
                Button("Low Cut") { model.setLowCut(strip.id, on: !strip.lowCut, hz: strip.lowCutHz) }
                    .buttonStyle(DeskButton(selected: strip.lowCut, horizontal: 7))
                    .accessibilityValue(strip.lowCut ? "On" : "Off")
                Button("High Cut") { model.setHighCut(strip.id, on: !strip.highCut, hz: strip.highCutHz) }
                    .buttonStyle(DeskButton(selected: strip.highCut, horizontal: 7))
                    .accessibilityValue(strip.highCut ? "On" : "Off")
            }
            .font(.caption)
        }
    }

    private var overviewEQ: some View {
        DeskSection("") {
            overviewHeader("EQ", block: .section(.eq))
            Button { openBlock(.section(.eq)) } label: {
                SpectrumPlot(frequencies: model.rtaFrequencies, frame: nil,
                             curve: model.frequencyResponse(strip.id, scope: .equalizer),
                             maxFrequency: 20_000,
                             showSpectrumScale: false)
                    .frame(height: 94)
                    .opacity(strip.eq ? 1 : 0.55)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Open channel EQ")
            .accessibilityValue(strip.eq ? "Enabled" : "Bypassed")
        }
    }

    private var overviewMain: some View {
        DeskSection("") {
            overviewHeader("Main", block: sections.contains(.sends) ? .section(.sends) : nil)
            DeskSlider("Pan", value: strip.pan, range: -100...100, display: panText(strip.pan)) {
                model.setPan(strip.id, $0)
            }

            let mains = model.strips.filter { $0.id.kind == SendKind.mains.rawValue }
            if strip.id.kind < SendKind.mains.rawValue {
                HStack(spacing: 3) {
                    ForEach(mains) { main in
                        if let send = model.send(for: strip.id, to: main.id) {
                            Button("\(main.id.index + 1)") { model.setSendEnabled(strip.id, main.id, !send.enabled) }
                                .buttonStyle(DeskButton(color: .deskSend, selected: send.enabled, horizontal: 4))
                                .accessibilityLabel("Main \(main.id.index + 1) send")
                                .accessibilityValue(send.enabled ? "On" : "Off")
                        }
                    }
                }
            }
            if model.soloMode == .live {
                Picker("Solo Bus", selection: Binding(get: { model.soloBus(for: strip.id) }, set: {
                    model.setSoloBus($0, for: strip.id)
                })) {
                    ForEach(MixerSoloBus.allCases) { bus in Text(bus.title).tag(bus) }
                }
                .pickerStyle(.menu)
                .font(.caption)
            }
            if hasInput {
                Toggle("Solo Safe", isOn: Binding(get: { model.isSoloSafe(strip.id) }, set: {
                    model.setSoloSafe($0, for: strip.id)
                }))
                .font(.caption)
                .accessibilityHint("Keep this input audible when other inputs are soloed in place")
            }
        }
    }

    private var overviewLevel: some View {
        DeskSection("Level") {
            Button("Mute") { model.pressMute(strip.id) }
                .buttonStyle(DeskButton(color: strip.inheritedMute && !strip.muted ? .deskWarn : .deskMute,
                                        selected: strip.muted || strip.inheritedMute))
            HStack(spacing: 8) {
                MeterPair(left: strip.levelLeft, right: strip.stereo ? strip.levelRight : -144)
                    .frame(width: 26)
                    .accessibilityLabel(hasInput ? "Input level" : "Output level")
                VerticalFader(value: strip.fader, color: .deskAccent, title: "Channel level") {
                    model.setFader(strip.id, $0)
                }
                .frame(maxWidth: 55)
            }
            .frame(height: 132)

            Text(faderText(strip.fader))
                .font(.caption.monospacedDigit())
                .foregroundStyle(Color.deskAccent)
            Button("Solo") { model.setSolo(strip.id, !strip.solo) }
                .buttonStyle(DeskButton(color: .deskWarn, selected: strip.solo))
            if !hasInput {
                Button(strip.stereo ? "Stereo" : "Mono") { model.setStereo(strip.id, !strip.stereo) }
                    .buttonStyle(DeskButton(selected: !strip.stereo))
                    .accessibilityHint("Switch between stereo and mono")
            }
        }
    }

    @ViewBuilder
    private func overviewHeader(_ title: String, block: BlockTab?) -> some View {
        if let block {
            Button { openBlock(block) } label: {
                HStack(spacing: 4) {
                    Text(title).font(.headline)
                    Spacer(minLength: 0)
                    Image(systemName: "arrow.up.right").font(.caption2.weight(.semibold))
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Open \(title)")
        } else {
            Text(title).font(.headline).accessibilityAddTraits(.isHeader)
        }
    }

    private var overviewShortcuts: some View {
        HStack(spacing: 7) {
            Button { section = .inserts } label: {
                VStack(alignment: .leading, spacing: 3) {
                    Label("Channel Effects", systemImage: "waveform.path.badge.plus")
                    Text(insertSummary).font(.caption2).foregroundStyle(Color.deskDim).lineLimit(1)
                }
            }
            .buttonStyle(DeskButton(horizontal: 10))
            .accessibilityLabel("Channel Effects")
            .accessibilityValue(insertSummary)

            if sections.contains(.sends) {
                Button { section = .sends } label: {
                    Label(strip.id.kind == 0 ? "Sends & Tap Point" : "Sends", systemImage: "arrow.triangle.branch")
                }
                .buttonStyle(DeskButton(color: .deskSend, horizontal: 10))
            }
        }
    }

    private var colorEditor: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Channel color").font(.headline)
            if hasInput {
                Toggle("Follow input customization", isOn: Binding(get: { strip.customizationLinked }, set: {
                    model.setCustomizationLinked(strip.id, $0)
                }))
                .font(.subheadline)
                .accessibilityHint("Use and edit the linked input’s color")
                if strip.usesInputColor {
                    Label("Color is shared with the active input", systemImage: "link")
                        .font(.caption)
                        .foregroundStyle(Color.channelTint(strip.colorIndex))
                }
            }
            Text("Saved channel color · \(colorName(strip.storedColorIndex))")
                .font(.caption)
                .foregroundStyle(Color.deskDim)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 6), spacing: 4) {
                ForEach(1...18, id: \.self) { index in
                    Button { model.setColor(strip.id, index) } label: {
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color.channelTint(index))
                            .overlay {
                                if index == strip.colorIndex {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundStyle(Color.desk)
                                }
                            }
                            .padding(4)
                            .frame(height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(colorName(index))
                    .accessibilityAddTraits(index == strip.colorIndex ? .isSelected : [])
                }
            }
        }
        .padding(14)
        .frame(maxWidth: 420, alignment: .leading)
        .background(Color.deskPanel, in: RoundedRectangle(cornerRadius: 10))
    }


    private var tagEditor: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Channel tags").font(.headline)
            TextField("Comma-separated tags", text: $draftTags)
                .textFieldStyle(.roundedBorder)
                .submitLabel(.done)
                .onSubmit(saveTags)
            HStack {
                Button("Cancel") { overviewTab = .overview }
                    .buttonStyle(DeskButton())
                Spacer()
                Button("Save Tags", action: saveTags)
                    .buttonStyle(DeskButton(selected: true))
                    .disabled(normalizedTags == savedTags)
            }
        }
        .padding(14)
        .frame(maxWidth: 420, alignment: .leading)
        .background(Color.deskPanel, in: RoundedRectangle(cornerRadius: 10))
    }

    private static let colorNames = [
        "Dark Blue", "Indigo", "Violet", "Teal", "Green", "Lime", "Yellow", "Brown", "Red",
        "Salmon", "Pink", "Magenta", "Olive", "Blue", "Orange", "Turquoise", "Gray", "Lavender"
    ]

    private func colorName(_ index: Int) -> String {
        let position = index - 1
        return Self.colorNames.indices.contains(position) ? Self.colorNames[position] : "Default"
    }

    private var normalizedTags: String {
        draftTags.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: ",")
    }

    private func refreshTags() {
        let tags = model.tags(for: strip.id)
        if overviewTab != .tags || draftTags == savedTags { draftTags = tags }
        savedTags = tags
    }

    private func saveTags() {
        let tags = normalizedTags
        if tags != savedTags {
            model.setTags(strip.id, tags)
            savedTags = tags
        }
        overviewTab = .overview
    }

    private var inputSummary: String {
        if strip.activeInput <= 0 { return "Off" }
        let patch = strip.usingAltInput ? "ALT" : "MAIN"
        if model.audioDevice == .builtIn {
            let active = strip.activeInput == 1 ? model.audioDevice.inputTitle(1) : "Saved Source \(strip.activeInput)"
            return "\(patch) · \(active)"
        }
        if strip.stereo && strip.activeInputRight > 0 { return "\(patch) · USB \(strip.activeInput) / \(strip.activeInputRight)" }
        return "\(patch) · USB \(strip.activeInput)"
    }

    private var insertSummary: String {
        let effects = [false, true].compactMap { post -> String? in
            guard let insert = model.insert(for: strip.id, post: post) else { return nil }
            if insert.mode != .fx { return insert.enabled ? insert.mode.title : nil }
            guard let slot = model.fxSlots.first(where: { $0.id == insert.slot }), slot.model > 0 else { return nil }
            return insert.enabled && !slot.bypassed ? slot.name : "\(slot.name) (off)"
        }
        return effects.isEmpty ? "Add an insert effect" : effects.joined(separator: " · ")
    }

    private func rename() {
        let name = draftName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        model.setName(strip.id, name)
    }

    private func panText(_ number: Double) -> String {
        let pan = Int(number.isFinite ? number.rounded() : 0)
        if pan == 0 { return "Center" }
        return "\(pan < 0 ? "L" : "R") \(abs(pan))"
    }

    private var inputSection: some View {
        DeskSection("Input") {
            HStack(spacing: 14) {
                Picker("Signal source", selection: Binding(get: { strip.altSelected }, set: { choice in
                    if model.setInputSelection(strip.id, usingAlt: choice) { editingAltInput = choice }
                })) {
                    Text("MAIN").tag(false)
                    Text("ALT").tag(true)
                }
                .pickerStyle(.segmented)
                .disabled(!strip.canSelectInput)
                Text(inputSummary).font(.subheadline.weight(.medium)).foregroundStyle(Color.deskDim)
            }

            Picker("Edit patch", selection: $editingAltInput) {
                Text("Main Patch").tag(false)
                Text("Alternate Patch").tag(true)
            }
            .pickerStyle(.menu)

            let leftPort = editingAltInput ? strip.altInput : strip.mainInput
            let rightPort = editingAltInput ? strip.altInputRight : strip.mainInputRight
            let count = model.routeInputCount
            HStack(alignment: .center, spacing: 18) {
                Picker("Left source", selection: Binding(get: { leftPort }, set: {
                    patchInput(left: $0, right: $0 == 0 ? 0 : rightPort)
                })) {
                    Text("Off").tag(0)
                    ForEach(1...count, id: \.self) { Text(model.audioDevice.inputTitle($0)).tag($0) }
                    if leftPort > count { Text("Saved Source \(leftPort)").tag(leftPort) }
                }
                .pickerStyle(.menu)
                .frame(maxWidth: .infinity, alignment: .leading)

                Picker("Right source", selection: Binding(get: { rightPort }, set: {
                    patchInput(left: leftPort, right: $0)
                })) {
                    Text(editingAltInput && strip.stereo && model.audioDevice == .usb ? "Next USB Input" : "Mono").tag(0)
                    ForEach(1...count, id: \.self) { Text(model.audioDevice.inputTitle($0)).tag($0) }
                    if rightPort > count { Text("Saved Source \(rightPort)").tag(rightPort) }
                }
                .pickerStyle(.menu)
                .disabled(leftPort == 0 || (editingAltInput && !strip.stereo))
                .frame(maxWidth: .infinity, alignment: .leading)

                if !editingAltInput {
                    Button(strip.stereo ? "Use Mono" : "Pair Next Input") {
                        patchInput(left: leftPort, right: strip.stereo ? 0 : min(count, leftPort + 1))
                    }
                    .buttonStyle(DeskButton())
                    .disabled(leftPort == 0 || (!strip.stereo && leftPort >= count))
                }
            }

            sourceGainControls(left: leftPort, right: rightPort)

            HStack(spacing: 12) {
                DeskSlider("Trim", value: strip.trim, range: -18...18, display: faderText(strip.trim),
                           update: { model.setTrim(strip.id, $0) })
                DeskSlider("Balance", value: strip.balance, range: -9...9, display: faderText(strip.balance),
                           update: { model.setBalance(strip.id, $0) })
                    .disabled(!strip.stereo)
            }

            if strip.stereo {
                DeskSlider("Stereo Width", value: strip.width, range: -150...150,
                           display: "\(Int(strip.width.rounded()))%",
                           update: { model.setWidth(strip.id, $0) })
            }

            Toggle("Invert polarity", isOn: Binding(get: { strip.polarityInverted }, set: {
                model.setPolarity(strip.id, inverted: $0)
            }))
            Divider().overlay(Color.deskLine)
            delayControls
        }
    }

    @ViewBuilder
    private func sourceGainControls(left leftPort: Int, right rightPort: Int) -> some View {
        let resolvedRight = strip.stereo && leftPort > 0 ? (rightPort > 0 ? rightPort : leftPort + 1) : 0
        let leftGain = model.inputSourceGain(leftPort)
        let rightGain = model.inputSourceGain(resolvedRight).flatMap { gain in
            gain.sourceID == leftGain?.sourceID ? nil : Optional(gain)
        }

        if leftGain != nil || rightGain != nil {
            HStack(spacing: 12) {
                if let leftGain {
                    DeskSlider(rightGain == nil ? "Source Gain" : "Left Source Gain",
                               value: leftGain.value, range: leftGain.range, display: faderText(leftGain.value)) {
                        model.setInputSourceGain(leftPort, $0)
                    }
                }
                if let rightGain {
                    DeskSlider("Right Source Gain", value: rightGain.value, range: rightGain.range,
                               display: faderText(rightGain.value)) {
                        model.setInputSourceGain(resolvedRight, $0)
                    }
                }
            }
            Text("Source Gain is digital and applies to all channels using that input. Trim adjusts this channel.")
                .font(.caption).foregroundStyle(Color.deskDim)
        }
    }

    private func patchInput(left: Int, right: Int) {
        if editingAltInput { model.setAltInput(strip.id, left: left, right: right) }
        else { model.setInput(strip.id, left: left, right: right) }
    }

    private var delayControls: some View {
        VStack(alignment: .leading, spacing: 5) {
            Toggle("Delay", isOn: Binding(get: { strip.delayEnabled }, set: { model.setDelayEnabled(strip.id, $0) }))
            DeskSlider("Delay time", value: log(max(1.0 / 3, strip.delayMs)), range: log(1.0 / 3)...log(500),
                       display: "\(strip.delayMs.formatted(.number.precision(.fractionLength(2)))) ms") {
                model.setDelayMilliseconds(strip.id, exp($0))
            }
            .disabled(!strip.delayEnabled)
        }
    }

    private var filterSection: some View {
        DeskSection("Filter") {
            ChannelResponseView(model: model, source: strip.id, scope: .filter)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 192), spacing: 12)], spacing: 12) {
                cutoffControls(highPass: true)
                cutoffControls(highPass: false)
            }
        }
    }

    private func cutoffControls(highPass: Bool) -> some View {
        let name = highPass ? "High-pass" : "Low-pass"
        let enabled = highPass ? strip.lowCut : strip.highCut
        let hz = highPass ? strip.lowCutHz : strip.highCutHz
        let slope = highPass ? strip.lowCutSlope : strip.highCutSlope
        let range: ClosedRange<Double> = highPass ? 20...2_000 : 50...20_000
        let slopes = highPass ? [6, 12, 18, 24] : [6, 12]
        return VStack(alignment: .leading, spacing: 6) {
            Toggle(name, isOn: Binding(get: { enabled }, set: { setCutoff(highPass: highPass, active: $0, frequency: hz) }))
            DeskSlider("Cutoff", value: log(max(range.lowerBound, hz)), range: log(range.lowerBound)...log(range.upperBound),
                       display: "\(hz.formatted(.number.precision(.fractionLength(0)))) Hz") {
                setCutoff(highPass: highPass, active: enabled, frequency: exp($0))
            }
            .disabled(!enabled)
            Picker("Slope", selection: Binding(get: { slope }, set: {
                if highPass { model.setLowCutSlope(strip.id, $0) } else { model.setHighCutSlope(strip.id, $0) }
            })) {
                ForEach(slopes.indices, id: \.self) { index in Text("\(slopes[index]) dB/oct").tag(index) }
            }
            .pickerStyle(.menu)
            .disabled(!enabled)
        }
        .padding(9)
        .background(Color.deskControl, in: RoundedRectangle(cornerRadius: 8))
    }

    private func setCutoff(highPass: Bool, active: Bool, frequency: Double) {
        if highPass { model.setLowCut(strip.id, on: active, hz: frequency) }
        else { model.setHighCut(strip.id, on: active, hz: frequency) }
    }

    private func processorSection(block: Int, title: String, parameters: [MixerParameter]) -> some View {
        DeskSection(block == 1 ? "" : title) {
            let enabled = [strip.gate, strip.eq, strip.dynamics][block]
            let models = model.processorModels(strip.id, block: block)
            let bands = block == 1 ? eqBands(parameters, models: models) : []
            let band = selectedBand(in: bands)
            HStack {
                if !models.isEmpty {
                    Picker("Model", selection: Binding(get: { model.selectedProcessorModel(strip.id, block: block) }, set: {
                        model.setProcessorModel(strip.id, block: block, model: $0)
                    })) {
                        ForEach(models) { model in Text(model.name).tag(model.id) }
                    }
                    .pickerStyle(.menu)
                }

                Spacer()

                if let band, let index = bands.firstIndex(where: { $0.id == band.id }) {
                    listenButton(.eqBand, title: "Band Solo", band: index)
                } else if block != 1 {
                    listenButton(block == 0 ? .gateKey : .dynamicsKey, title: "Key Solo")
                }
                Toggle(block == 1 ? (enabled ? "EQ On" : "EQ Off") : (enabled ? "Enabled" : "Bypassed"), isOn: Binding(get: { enabled }, set: {
                    model.setProcessingEnabled(strip.id, block: block, enabled: $0)
                }))
                .fixedSize()
                .accessibilityLabel("\(title) enabled")
            }

            if block == 1 {
                ChannelResponseView(model: model, source: strip.id, scope: .equalizer, equalizer: band.map { selected in
                    EqualizerGraphEditing(bands: bands, selected: selected.id, enabled: enabled,
                                          select: { selectEQBand($0, in: bands) }, move: moveEQBand)
                })
                if !enabled || strip.eqMix <= 0 {
                    Text(enabled ? "Mix is at 0%. Increase Mix to hear EQ." : "EQ is bypassed. Turn it on to hear your adjustments.")
                        .font(.caption.weight(.medium)).foregroundStyle(Color.deskWarn)
                }
                if let band { eqBandControls(band, bands: bands) }
                DeskSlider("Mix", value: strip.eqMix, range: 0...125, display: percentText(strip.eqMix)) {
                    model.setProcessorMix(strip.id, block: block, value: $0)
                }
            } else {
                if !model.audioRunning || !model.listenMonitorAvailable {
                    HStack(spacing: 8) {
                        Text(model.audioRunning ? "Assign a spare monitor output for solo listening." : "Solo listening is unavailable in the UI preview.")
                            .font(.caption).foregroundStyle(Color.deskDim)
                        Button("Monitor Setup", action: onOpenMonitorSetup)
                            .buttonStyle(DeskButton(horizontal: 8))
                    }
                }
                dynamicsGraph(block: block, enabled: enabled)
                sidechainControls(block: block)
                if block == 2 {
                    HStack(spacing: 14) {
                        DeskSlider("Mix", value: strip.dynamicsMix, range: 0...100, display: percentText(strip.dynamicsMix)) {
                            model.setProcessorMix(strip.id, block: block, value: $0)
                        }
                        DeskSlider("Gain", value: strip.dynamicsGain, range: -6...12, display: faderText(strip.dynamicsGain)) {
                            model.setDynamicsGain(strip.id, $0)
                        }
                    }
                    crossoverControls()
                }
            }

            if parameters.isEmpty {
                Text("This model has no adjustable parameters.").font(.callout).foregroundStyle(Color.deskDim)
            } else if bands.isEmpty {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 196), spacing: 10)], spacing: 10) {
                    ForEach(parameters) { parameter in
                        ParameterEditor(parameter: parameter) {
                            model.setParameterPosition(strip.id, block: block, parameter: parameter.id, position: $0)
                        }
                    }
                }
            }
        }
    }

    private func eqBands(_ parameters: [MixerParameter], models: [MixerProcessorModel]? = nil) -> [EqualizerBand] {
        let selectedModel = model.selectedProcessorModel(strip.id, block: 1)
        guard (models ?? model.processorModels(strip.id, block: 1)).first(where: { $0.id == selectedModel })?.token == "STD"
        else { return [] }
        let byToken = Dictionary(uniqueKeysWithValues: parameters.map { ($0.token, $0) })
        return ["l", "1", "2", "3", "4", "5", "6", "h"].compactMap { id in
            guard let gain = byToken[id + "g"], let frequency = byToken[id + "f"], let q = byToken[id + "q"]
            else { return nil }
            return EqualizerBand(id: id, gain: gain, frequency: frequency, q: q, shape: byToken[id + "eq"])
        }
    }

    private func selectedBand(in bands: [EqualizerBand]) -> EqualizerBand? {
        if model.listening?.matches(.eqBand, strip: strip.id) == true,
           let band = model.listening?.band, bands.indices.contains(band) { return bands[band] }
        return bands.first { $0.id == selectedEQBandID } ?? bands.first
    }

    private func selectEQBand(_ id: String, in bands: [EqualizerBand]) {
        selectedEQBandID = id
        if let index = bands.firstIndex(where: { $0.id == id }) {
            model.selectListenBand(index, strip: strip.id)
        }
    }

    private func moveEQBand(_ band: EqualizerBand, frequency: Double, gain: Double) {
        model.setParameterValues(strip.id, block: 1, values: [(band.frequency.id, frequency), (band.gain.id, gain)])
    }

    private func eqBandControls(_ band: EqualizerBand, bands: [EqualizerBand]) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                ForEach(bands) { item in
                    Button(item.label) { selectEQBand(item.id, in: bands) }
                        .buttonStyle(DeskButton(selected: item.id == band.id, horizontal: 6))
                        .accessibilityLabel(item.title)
                        .accessibilityAddTraits(item.id == band.id ? .isSelected : [])
                }
                Spacer(minLength: 1)
                Button("Reset Band") {
                    model.setParameterValues(strip.id, block: 1, values: band.parameters.map { ($0.id, $0.defaultValue) })
                    registerFineAdjustment(nil)
                }
                .buttonStyle(DeskButton(horizontal: 8))
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), spacing: 6)], spacing: 6) {
                ForEach(band.parameters) { parameter in
                    ParameterEditor(parameter: parameter) {
                        model.setParameterPosition(strip.id, block: 1, parameter: parameter.id, position: $0)
                    }
                }
            }
        }
    }

    private func listenButton(_ mode: MixerListenMode, title: String, available: Bool = true, band: Int = 0) -> some View {
        let active = model.listening?.matches(mode, strip: strip.id) == true
        return Button(title) { model.toggleListen(strip.id, mode: mode, band: band) }
            .buttonStyle(DeskButton(color: .deskWarn, selected: active, horizontal: 8))
            .disabled(!active && (!available || !model.audioRunning || !model.listenMonitorAvailable))
            .accessibilityValue(active ? "On" : "Off")
            .accessibilityHint("Listen on the assigned solo monitor")
    }

    private func percentText(_ value: Double) -> String {
        value.isFinite ? "\(Int(value.rounded()))%" : "—"
    }

    private func sidechainControls(block: Int) -> some View {
        let key = model.sidechain(strip.id, block: block)
        let sources = model.strips.filter { ($0.id.kind == 0) == (strip.id.kind == 0) }
        let keyOrder = sources.first(where: { $0.id == key.source })?.processOrder ?? -1
        let channelTaps = model.channelTapNames(processOrder: keyOrder)
        let mixTaps = ["Input sum", "After dynamics", "Pre-fader", "Post-fader", "After EQ", "After insert 2"]
        let taps = key.source?.kind == 0 ? channelTaps : mixTaps
        let filters = ["Flat", "Low-pass", "High-pass", "Band-pass", "Notch"]

        return VStack(alignment: .leading, spacing: 8) {
            Text("Sidechain").font(.subheadline.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Key source").font(.caption).foregroundStyle(Color.deskDim)
                    Picker("Key source", selection: Binding(get: { key.source }, set: {
                        model.setSidechainSource(strip.id, block: block, source: $0)
                    })) {
                        Text(key.sourceUnavailable ? "Self · missing source" : "Self").tag(nil as StripID?)
                        if let source = key.source, !sources.contains(where: { $0.id == source }),
                           let imported = model.strips.first(where: { $0.id == source }) {
                            Text(stripTitle(imported)).tag(Optional(source))
                        }
                        ForEach(sources) { source in
                            Text(stripTitle(source)).tag(Optional(source.id))
                        }
                    }
                    .pickerStyle(.menu)
                }

                if key.source != nil {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Key tap").font(.caption).foregroundStyle(Color.deskDim)
                        Picker("Key tap", selection: Binding(get: { key.tap }, set: {
                            model.setSidechainTap(strip.id, block: block, tap: $0)
                        })) {
                            ForEach(taps.indices, id: \.self) { index in Text(taps[index]).tag(index) }
                        }
                        .pickerStyle(.menu)
                    }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Detector filter").font(.caption).foregroundStyle(Color.deskDim)
                    Picker("Detector filter", selection: Binding(get: { key.filter }, set: {
                        model.setSidechainFilter(strip.id, block: block, filter: $0)
                    })) {
                        ForEach(filters.indices, id: \.self) { index in Text(filters[index]).tag(index) }
                    }
                    .pickerStyle(.menu)
                }
            }

            if key.filter != 0 {
                HStack(spacing: 12) {
                    DeskSlider("Key frequency", value: log(key.frequency), range: log(20)...log(20_000),
                               display: "\(Int(key.frequency.rounded())) Hz") {
                        model.setSidechainFilter(strip.id, block: block, frequency: exp($0))
                    }
                    if key.filter == 3 || key.filter == 4 {
                        DeskSlider("Key Q", value: log(key.q), range: log(0.44)...log(10),
                                   display: key.q.formatted(.number.precision(.fractionLength(2)))) {
                            model.setSidechainFilter(strip.id, block: block, q: exp($0))
                        }
                    }
                }
            }
        }
    }

    private func crossoverControls() -> some View {
        let crossover = model.crossover(strip.id)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Text("Crossover").font(.subheadline.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                Picker("Crossover mode", selection: Binding(get: { crossover.mode }, set: {
                    model.setCrossover(strip.id, mode: $0)
                })) {
                    ForEach(MixerCrossoverMode.allCases) { mode in Text(mode.title).tag(mode) }
                }
                .pickerStyle(.menu)
                Spacer(minLength: 0)
                listenButton(.crossover, title: "Xover Solo", available: crossover.mode != .flat)
                Button(crossoverExpanded ? "Hide Details" : "Graph & Settings") { crossoverExpanded.toggle() }
                    .buttonStyle(DeskButton(selected: crossoverExpanded, horizontal: 8))
                    .accessibilityLabel(crossoverExpanded ? "Hide crossover details" : "Show crossover graph and settings")
            }

            if crossoverExpanded {
                SpectrumPlot(frequencies: model.rtaFrequencies, frame: nil, curve: model.crossoverResponse(strip.id),
                             maxFrequency: 20_000,
                             showSpectrumScale: false, responseRange: 30)
                    .frame(height: 120)
                    .accessibilityLabel("Dynamics crossover response in decibels")
                HStack(spacing: 10) {
                    ForEach(crossoverParameters(crossover)) { control in
                        DeskSlider(control.title, value: control.position, range: 0...1, display: control.text, update: control.update)
                    }
                }
            }
        }
    }

    private func crossoverParameters(_ crossover: MixerCrossover) -> [ChannelQuickParameter] {
        let id = strip.id
        var controls = [
            ChannelQuickParameter(id: "xover-frequency", title: "Frequency", text: "\(Int(crossover.frequency.rounded())) Hz",
                                  position: log(crossover.frequency / 20) / log(1000)) {
                model.setCrossover(id, frequency: 20 * pow(1000, $0))
            }
        ]
        if crossover.mode != .flat {
            controls.append(ChannelQuickParameter(id: "xover-depth", title: "Depth", text: faderText(crossover.depth),
                                                  position: (crossover.depth + 30) / 60) {
                model.setCrossover(id, depth: $0 * 60 - 30)
            })
        }
        if crossover.mode == .peak {
            controls.append(ChannelQuickParameter(id: "xover-q", title: "Q",
                                                  text: crossover.q.formatted(.number.precision(.fractionLength(2))),
                                                  position: log(crossover.q / 0.4) / log(10)) {
                model.setCrossover(id, q: 0.4 * pow(10, $0))
            })
        }
        return controls
    }

    private func dynamicsGraph(block: Int, enabled: Bool) -> some View {
        let gate = block == 0
        let detector = enabled ? (gate ? strip.gateDetectorDb : strip.dynamicsDetectorDb) : -120
        let reduction = enabled ? (gate ? strip.gateReductionDb : strip.dynamicsReductionDb) : 0
        return DynamicsTransferPlot(
            outputs: model.dynamicsCurve(strip.id, block: block, inputs: DynamicsTransferPlot.inputs),
            detector: detector, reduction: reduction, enabled: enabled
        )
    }

    private var sendKinds: [SendKind] {
        switch strip.id.kind {
        case 0...2: SendKind.allCases
        case 3: [.matrices]
        default: []
        }
    }

    private var sendsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            let current = sendKinds.contains(sendKind) ? sendKind : (sendKinds.first ?? .mains)
            HStack(spacing: 6) {
                ForEach(sendKinds) { kind in
                    Button(kind.title) { sendKind = kind }
                        .buttonStyle(DeskButton(color: .deskSend, selected: kind == current))
                        .accessibilityAddTraits(kind == current ? .isSelected : [])
                }
            }

            if strip.id.kind == 0 { sendSignalChain }
            else {
                Text("Tap sends take the signal before the fader on this strip.")
                    .font(.caption)
                    .foregroundStyle(Color.deskDim)
            }

            let destinations = model.strips.filter { $0.id.kind == current.rawValue && $0.id != strip.id }
            if destinations.isEmpty {
                DeskSection("") { Text("No \(current.title.lowercased()) available.").foregroundStyle(Color.deskDim) }
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 10)], spacing: 10) {
                    ForEach(destinations) { destination in
                        if let send = model.send(for: strip.id, to: destination.id) {
                            sendCard(destination, send: send)
                        }
                    }
                }
            }
        }
    }

    private var sendSignalChain: some View {
        let taps = model.channelTapNames(processOrder: strip.processOrder)
        let orders = model.channelProcessingOrders
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("Tap Point").font(.headline).accessibilityAddTraits(.isHeader)
                if taps.indices.contains(strip.tapPoint) {
                    Text(taps[strip.tapPoint])
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.deskSend)
                }
                Spacer(minLength: 4)
                Picker("Processing order", selection: Binding(get: { strip.processOrder }, set: {
                    model.setProcessOrder(strip.id, $0)
                })) {
                    ForEach(orders.indices, id: \.self) { index in
                        Text(orders[index].joined(separator: " → ")).tag(index)
                    }
                }
                .pickerStyle(.menu)
                .font(.caption)
            }

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 4) {
                    ForEach(taps.indices, id: \.self) { index in
                        tapPointKey(index, title: taps[index]).frame(minWidth: 56)
                    }
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 90), spacing: 4)], spacing: 4) {
                    ForEach(taps.indices, id: \.self) { index in
                        tapPointKey(index, title: taps[index])
                    }
                }
            }

            Text(strip.tapPoint >= 6
                 ? "TAP sends follow the channel fader at this point."
                 : "Applies to all sends set to TAP on this channel.")
                .font(.caption)
                .foregroundStyle(strip.tapPoint >= 6 ? Color.deskWarn : Color.deskDim)

            channelTapTools
        }
        .padding(10)
        .background(Color.deskPanel, in: RoundedRectangle(cornerRadius: 10))
        .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(Color.deskLine, lineWidth: 1) }
    }

    private func tapPointKey(_ index: Int, title: String) -> some View {
        let selected = strip.tapPoint == index
        return Button {
            model.setChannelTapPoint(strip.id, index)
        } label: {
            VStack(spacing: 3) {
                Text("\(index + 1)")
                    .font(.system(.caption2, design: .monospaced).weight(.bold))
                    .frame(width: 24, height: 16)
                    .background(selected ? Color.deskSend.opacity(0.24) : Color.desk, in: Capsule())
                Text(title)
                    .font(.system(size: 10, weight: selected ? .semibold : .medium))
                    .multilineTextAlignment(.center)
                    .lineLimit(2, reservesSpace: true)
                    .minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity, minHeight: 51)
            .foregroundStyle(selected ? Color.deskSend : Color.deskDim)
            .background(selected ? Color.deskSend.opacity(0.12) : Color.deskControl,
                        in: RoundedRectangle(cornerRadius: 7))
            .overlay {
                RoundedRectangle(cornerRadius: 7)
                    .strokeBorder(selected ? Color.deskSend.opacity(0.6) : Color.deskLine, lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Tap \(index + 1), \(title)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func sendCard(_ destination: MixerStrip, send: MixerSend) -> some View {
        let target = destination.id
        let source = strip.id
        let destinationTitle = stripTitle(destination)
        return DeskSection(destinationTitle) {
            HStack(spacing: 8) {
                Button(send.enabled ? "Send On" : "Send Off") { model.setSendEnabled(source, target, !send.enabled) }
                    .buttonStyle(DeskButton(color: .deskSend, selected: send.enabled))
                    .accessibilityLabel("\(destinationTitle) send")
                    .accessibilityValue(send.enabled ? "On" : "Off")

                Picker("Send mode", selection: Binding(get: { send.mode }, set: { model.setSendMode(source, target, $0) })) {
                    Text("Tap").tag(MixerSendMode.tap)
                    Text("Post").tag(MixerSendMode.post)
                    if target.kind == 2 { Text("Group").tag(MixerSendMode.group) }
                }
                .pickerStyle(.menu)
                .fixedSize()
                .accessibilityLabel("\(destinationTitle) send mode")

                Spacer(minLength: 0)

                Button(displayOnly ? "Mix Sends" : "On Faders") { onShowSends(target) }
                    .buttonStyle(DeskButton(color: .deskSend, horizontal: 8))
                    .accessibilityLabel(displayOnly ? "Show mix sends to \(destinationTitle)" : "Show sends to \(destinationTitle) on faders")
            }

            if send.isGroup {
                Text("Level follows the channel fader.")
                    .font(.callout).foregroundStyle(Color.deskDim)
                    .frame(minHeight: 50, alignment: .topLeading)
            } else {
                if send.mode == .tap, strip.id.kind == 0 {
                    let names = model.channelTapNames(processOrder: strip.processOrder)
                    if names.indices.contains(strip.tapPoint) {
                        Text("TAP \(strip.tapPoint + 1) · \(names[strip.tapPoint])")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.deskSend)
                    }
                }
                DeskSlider("Send level", value: send.level, range: -90...10, display: faderText(send.level)) {
                    model.setSendLevel(source, target, $0 <= -90 ? -144 : $0)
                }
                sendDetailControls(target, send: send)
            }
        }
    }

    private var channelTapTools: some View {
        let width = model.channelTapWidth(strip.id)
        let enabled = model.channelTapEqEnabled(strip.id)
        return HStack(alignment: .center, spacing: 12) {
            DeskSlider("Tap Width", value: width, range: -150...150, display: percentText(width)) {
                model.setChannelTapWidth(strip.id, $0)
            }
            .disabled(!strip.stereo)
            .accessibilityHint("Adjust stereo width for sends in Tap mode")

            Button(enabled ? "Tap EQ On" : "Tap EQ Off") {
                model.setChannelTapEqEnabled(strip.id, !enabled)
            }
                .buttonStyle(DeskButton(color: .deskSend, selected: enabled, horizontal: 10))
                .fixedSize()
                .accessibilityLabel("Tap EQ")
                .accessibilityValue(enabled ? "On" : "Off")

            Button("Edit") { showingTapEq = true }
                .buttonStyle(DeskButton(horizontal: 10))
                .accessibilityLabel("Edit Tap EQ bands")
                .sheet(isPresented: $showingTapEq) {
                    TapEqualizerEditor(model: model, channel: strip.id, name: stripTitle(strip))
                }
        }
    }

    @ViewBuilder
    private func sendDetailControls(_ destination: StripID, send: MixerSend) -> some View {
        if send.supportsPan || send.supportsIgnoreMute {
            DisclosureGroup(send.supportsIgnoreMute ? "Pan & Mute Options" : "Send Pan") {
                VStack(alignment: .leading, spacing: 10) {
                    if send.supportsPanLink {
                        HStack {
                            Text("Pan Link")
                                .font(.subheadline)
                            Spacer()
                            Picker("Pan Link", selection: Binding(get: { send.panLink }, set: {
                                model.setSendPanLink(strip.id, destination, $0)
                            })) {
                                Text("Independent").tag(SCMobileSendPanLink.independent)
                                Text("Linked").tag(SCMobileSendPanLink.linked)
                                Text("Linked Reversed").tag(SCMobileSendPanLink.reversed)
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                        }
                    }
                    if send.supportsPan {
                        let linked = send.panLink != .independent
                        let pan = linked ? (send.panLink == .reversed ? -strip.pan : strip.pan) : send.pan
                        DeskSlider("Send Pan", value: pan, range: -100...100, display: panText(pan)) {
                            model.setSendPan(strip.id, destination, $0)
                        }
                        .disabled(linked)
                    }
                    if send.supportsIgnoreMute && send.mode == .tap {
                        Toggle("Ignore Channel Mute", isOn: Binding(get: { send.ignoreMute }, set: {
                            model.setSendIgnoreMute(strip.id, destination, $0)
                        }))
                        .accessibilityHint("Keep this Tap send audible when its channel is muted")
                    }
                }
                .padding(.top, 8)
            }
            .font(.subheadline)
        }
    }

    private var insertSection: some View {
        DeskSection("Inserts") {
            if model.insert(for: strip.id, post: true) != nil {
                Picker("Insert position", selection: $editingPostInsert) {
                    Text("INS 1 · Pre-fader").tag(false)
                    Text("INS 2 · Post-fader").tag(true)
                }
                .pickerStyle(.segmented)
            }
            if let insert = selectedInsert {
                if editingPostInsert && strip.id.kind == 0 {
                    Picker("Insert mode", selection: Binding(get: { insert.mode }, set: {
                        registerFineAdjustment(nil)
                        model.setPostInsertMode(strip.id, $0)
                    })) {
                        ForEach(MixerInsertMode.allCases, id: \.self) { mode in Text(mode.title).tag(mode) }
                    }
                    .pickerStyle(.segmented)
                }
                if insert.mode == .fx { insertAssignment(insert) }
                else { automixControls(insert) }
            }
            if let slot = selectedInsertEffect {
                effectControls(slot)
            }
        }
        .sheet(isPresented: $choosingEffect) {
            InsertEffectPicker(model: model, strip: strip.id, channelName: stripTitle(strip),
                               post: editingPostInsert)
        }
    }

    private var selectedInsert: MixerInsert? { model.insert(for: strip.id, post: editingPostInsert) }

    private var selectedInsertEffect: MixerFXSlot? {
        guard let insert = selectedInsert, insert.mode == .fx else { return nil }
        return model.fxSlots.first { $0.id == insert.slot }
    }

    private var contextualEffect: Int? {
        guard section == .inserts else { return nil }
        return model.fxTapTempoSlot(for: strip.id, post: editingPostInsert)
            ?? model.fxTapTempoSlot(for: strip.id, post: !editingPostInsert)
    }

    private func automixControls(_ insert: MixerInsert) -> some View {
        let group = insert.mode == .automixX ? 0 : 1
        return VStack(alignment: .leading, spacing: 9) {
            Toggle("Include channel", isOn: Binding(get: { insert.enabled }, set: { model.setPostInsertEnabled(strip.id, $0) }))
            Toggle("Enable \(insert.mode.title) group", isOn: Binding(get: { model.automixEnabled(group: group) }, set: {
                model.setAutomixEnabled(group: group, $0)
            }))
            DeskSlider("Weight", value: insert.weightDb, range: -12...12, display: faderText(insert.weightDb)) {
                model.setAutomixWeight(strip.id, $0)
            }
            Text("Gain reduction \(faderText(insert.automixAttenuationDb))")
                .font(.callout).foregroundStyle(Color.deskDim)
                .monospacedDigit()
        }
    }

    private func insertAssignment(_ insert: MixerInsert) -> some View {
        let slot = selectedInsertEffect
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Text(slot.map(slotLabel) ?? "No effect assigned")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(slot == nil ? Color.deskDim : Color.deskText)
                    .lineLimit(2)
                Spacer(minLength: 0)
                Button(slot == nil ? "Add Effect" : "Change Effect") { choosingEffect = true }
                    .buttonStyle(DeskButton(selected: true))
            }

            if let slot {
                HStack(spacing: 10) {
                    Toggle("Insert On", isOn: Binding(get: { insert.enabled }, set: {
                        model.setInsert(strip.id, post: editingPostInsert, slot: insert.slot, enabled: $0)
                    }))
                    .fixedSize()
                    .disabled(!insert.enabled && slot.model <= 1)
                    Spacer(minLength: 0)
                    Button("Remove from Channel") { model.setInsert(strip.id, post: editingPostInsert, slot: -1, enabled: false) }
                        .buttonStyle(DeskButton(horizontal: 8))
                        .accessibilityHint("Leave the effect and its settings in the rack")
                }

                if slot.users > 1 {
                    Text("More than one insert uses this rack slot. Choose a separate slot for this channel.")
                        .font(.caption).foregroundStyle(Color.deskWarn)
                } else if slot.bypassed && slot.model > 1 {
                    Text("This effect is bypassed in the rack.")
                        .font(.caption).foregroundStyle(Color.deskWarn)
                } else if slot.model <= 1 {
                    Text(slot.model == 0 ? "This rack slot is empty." : "This effect needs the Mac plugin host.")
                        .font(.caption).foregroundStyle(Color.deskDim)
                }
            }
        }
    }

    private func effectControls(_ slot: MixerFXSlot) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 8) {
                if slot.model > 1 {
                    Toggle("FX Bypass", isOn: Binding(get: { slot.bypassed }, set: {
                        model.setFXBypass(slot: slot.id, bypassed: $0)
                    }))
                    .fixedSize()
                }
                if let period = model.fxTapTempoPeriod(slot: slot.id), period > 0 {
                    let bpm = (60_000 / period).formatted(.number.precision(.fractionLength(0)))
                    Button("TAP · \(bpm) BPM") { model.tapFXTempo(slot: slot.id) }
                        .buttonStyle(DeskButton(color: .deskBank, horizontal: 8))
                        .accessibilityLabel("Tap tempo for FX \(slot.id + 1)")
                }
                Spacer(minLength: 0)
                Button("Open Rack Slot") { onOpenEffect(slot.id) }
                    .buttonStyle(DeskButton(horizontal: 8))
            }

            if slot.model > 1 {
                HStack(spacing: 7) {
                    Button("Set Customization") {
                        model.applyInsertCustomization(strip.id, post: editingPostInsert)
                    }
                    .accessibilityHint("Names this channel for the effect and sets its effects icon")
                    Button(displayOnly ? "Focus FX" : "FX Spill") { onSpillEffect(slot.id) }
                    Button("Reset Parameters") { confirmingFxReset = true }
                }
                .buttonStyle(DeskButton(horizontal: 8))
                .confirmationDialog("Reset FX \(slot.id + 1) parameters?", isPresented: $confirmingFxReset, titleVisibility: .visible) {
                    Button("Reset Parameters", role: .destructive) { model.resetFXParameters(slot: slot.id) }
                }

                DeskSlider("FX Mix", value: slot.mix, range: 0...100, display: percentText(slot.mix)) {
                    model.setFXMix(slot: slot.id, mix: $0)
                }

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 196), spacing: 10)], spacing: 10) {
                    ForEach(model.fxParameters(slot: slot.id)) { parameter in
                        ParameterEditor(parameter: parameter) {
                            model.setFXParameterPosition(slot: slot.id, parameter: parameter.id, position: $0)
                        }
                    }
                }
            }
        }
    }

    private func slotLabel(_ slot: MixerFXSlot) -> String {
        "FX \(slot.id + 1) · \(slot.name)"
    }
}

@MainActor
private struct TapEqualizerEditor: View {
    @ObservedObject var model: MixerModel
    @Environment(\.dismiss) private var dismiss
    let channel: StripID
    let name: String
    @State private var selectedBand = 1

    var body: some View {
        NavigationStack {
            ScrollView {
                let band = model.channelTapEqBand(channel, band: selectedBand)
                let rate = 48_000.0
                DeskSection(name) {
                    Toggle("Tap EQ", isOn: Binding(get: { model.channelTapEqEnabled(channel) }, set: {
                        model.setChannelTapEqEnabled(channel, $0)
                    }))
                    Text("Shapes the signal for sends set to Tap.")
                        .font(.caption).foregroundStyle(Color.deskDim)
                    SpectrumPlot(frequencies: model.rtaFrequencies, frame: nil, curve: model.tapEqResponse(channel),
                                 maxFrequency: min(20_000, rate / 2), showSpectrumScale: false)
                        .frame(height: 150)
                    Picker("Tap EQ band", selection: $selectedBand) {
                        Text("Low Shelf").tag(0)
                        Text("Peak").tag(1)
                        Text("High Shelf").tag(2)
                    }
                    .pickerStyle(.segmented)
                    DeskSlider("Frequency", value: log(max(20, band.frequency)), range: log(20)...log(20_000),
                               display: "\(band.frequency.formatted(.number.precision(.fractionLength(0)))) Hz") {
                        model.setChannelTapEqBand(channel, band: selectedBand, frequency: exp($0))
                    }
                    DeskSlider("Gain", value: band.gain, range: -15...15, display: faderText(band.gain)) {
                        model.setChannelTapEqBand(channel, band: selectedBand, gain: $0)
                    }
                    DeskSlider("Q", value: log(max(0.442, band.q)), range: log(0.442)...log(10),
                               display: band.q.formatted(.number.precision(.fractionLength(2)))) {
                        model.setChannelTapEqBand(channel, band: selectedBand, q: exp($0))
                    }
                }
                .padding(18)
            }
            .background(Color.desk)
            .navigationTitle("Tap EQ")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

@MainActor
private struct InsertEffectPicker: View {
    @ObservedObject var model: MixerModel
    @Environment(\.dismiss) private var dismiss
    let strip: StripID
    let channelName: String
    let post: Bool
    @State private var source = Source.builtIn
    @State private var search = ""
    @State private var effects = [MixerProcessorModel]()
    @State private var reservations = [Int]()
    @State private var error: String?

    private enum Source: String, CaseIterable {
        case builtIn = "Built-in Effects"
        case rack = "Existing Rack Slot"
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Effect source", selection: $source) {
                    ForEach(Source.allCases, id: \.self) { option in Text(option.rawValue).tag(option) }
                }
                .pickerStyle(.segmented)
                .padding()

                List {
                    if source == .builtIn {
                        if visibleEffects.isEmpty {
                            Text("No matching built-in effects.").foregroundStyle(Color.deskDim)
                        }
                        ForEach(visibleEffects) { effect in
                            Button(effect.name) {
                                finish(model.addBuiltInEffect(effect.id, to: strip, post: post))
                            }
                        }
                    } else {
                        if rackSlots.isEmpty {
                            Text("No matching effects in the rack.").foregroundStyle(Color.deskDim)
                        }
                        ForEach(rackSlots) { slot in
                            let inUse = reservations.indices.contains(slot.id) && reservations[slot.id] > 0
                            Button {
                                finish(model.assignRackEffect(slot.id, to: strip, post: post))
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("FX \(slot.id + 1) · \(slot.name)")
                                    if inUse || slot.bypassed {
                                        Text(inUse ? "Assigned to another insert" : "Bypassed in the rack")
                                            .font(.caption).foregroundStyle(Color.deskDim)
                                    }
                                }
                            }
                            .disabled(inUse)
                        }
                    }
                }
                .listStyle(.plain)
            }
            .navigationTitle(post ? "INS 2 · \(channelName)" : "INS 1 · \(channelName)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .searchable(text: $search, prompt: "Find an effect")
            .onAppear {
                effects = model.fxModels(slot: 0).filter { $0.id > 1 }
                reservations = model.fxSlotReservations(for: strip, post: post)
            }
            .alert("Effect Assignment", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK", role: .cancel) { error = nil }
            } message: {
                Text(error ?? "")
            }
        }
    }

    private var visibleEffects: [MixerProcessorModel] {
        effects.filter { search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) }
    }

    private var rackSlots: [MixerFXSlot] {
        model.fxSlots.filter { slot in
            slot.model > 1 && (search.isEmpty || "FX \(slot.id + 1) \(slot.name)".localizedCaseInsensitiveContains(search))
        }
    }

    private func finish(_ succeeded: Bool) {
        if succeeded { dismiss(); return }
        reservations = model.fxSlotReservations(for: strip, post: post)
        error = model.notice ?? "This effect could not be assigned."
        model.notice = nil
    }
}

private struct DynamicsTransferPlot: View {
    static let inputs = (-72...0).map(Float.init)
    let outputs: [Float]
    let detector: Double
    let reduction: Double
    let enabled: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 12) {
                meter("Detector", value: detector <= -119 ? "−∞ dBFS" : format(detector, unit: "dBFS"), tint: .deskAccent)
                meter("Gain reduction", value: format(reduction, unit: "dB"), tint: .deskWarn)
            }

            if outputs.count == Self.inputs.count {
                Canvas { context, size in
                    let area = CGRect(x: 30, y: 13, width: size.width - 45, height: size.height - 36)
                    guard area.width > 0, area.height > 0 else { return }
                    drawGrid(context, in: area)
                    drawCurve(context, in: area)
                }
                .frame(height: 124)
                .background(Color.desk, in: RoundedRectangle(cornerRadius: 7))
                .overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(Color.deskLine, lineWidth: 1) }
                .accessibilityLabel("Static model transfer, detector input and model output in dBFS")
            }
        }
    }

    private func meter(_ label: String, value: String, tint: Color) -> some View {
        HStack(spacing: 5) {
            Text(label).foregroundStyle(Color.deskDim).lineLimit(1)
            Text(value).monospacedDigit().foregroundStyle(enabled ? tint : Color.deskDim).lineLimit(1)
        }
        .font(.caption.weight(.semibold))
        .accessibilityElement(children: .combine)
    }

    private func format(_ value: Double, unit: String) -> String {
        "\(value.formatted(.number.precision(.fractionLength(1)))) \(unit)"
    }

    private func point(input: Double, output: Double, in area: CGRect) -> CGPoint {
        let x = min(1, max(0, (input + 72) / 72))
        let y = min(1, max(0, (output + 72) / 72))
        return CGPoint(x: area.minX + x * area.width, y: area.maxY - y * area.height)
    }

    private func drawGrid(_ context: GraphicsContext, in area: CGRect) {
        var lines = Path()
        for value in [-72.0, -48.0, -24.0, 0.0] {
            let mark = point(input: value, output: value, in: area)
            lines.move(to: CGPoint(x: mark.x, y: area.minY))
            lines.addLine(to: CGPoint(x: mark.x, y: area.maxY))
            lines.move(to: CGPoint(x: area.minX, y: mark.y))
            lines.addLine(to: CGPoint(x: area.maxX, y: mark.y))
            let label = String(Int(value))
            drawLabel(context, label, at: CGPoint(x: area.minX - 12, y: mark.y))
            drawLabel(context, label, at: CGPoint(x: mark.x, y: area.maxY + 8))
        }
        context.stroke(lines, with: .color(.deskLine), lineWidth: 1)
        var unity = Path()
        unity.move(to: CGPoint(x: area.minX, y: area.maxY))
        unity.addLine(to: CGPoint(x: area.maxX, y: area.minY))
        context.stroke(unity, with: .color(.deskDim.opacity(0.6)), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
        drawLabel(context, "Detector input", at: CGPoint(x: area.midX, y: area.maxY + 17))
        drawLabel(context, "Model output", at: CGPoint(x: area.minX + 41, y: area.minY + 9))
    }

    private func drawCurve(_ context: GraphicsContext, in area: CGRect) {
        var curve = Path()
        for (index, output) in outputs.enumerated() where output.isFinite {
            let p = point(input: Double(Self.inputs[index]), output: Double(output), in: area)
            if curve.isEmpty { curve.move(to: p) }
            else { curve.addLine(to: p) }
        }
        context.stroke(curve, with: .color(enabled ? .deskAccent : .deskDim), lineWidth: 2)
        if enabled, detector >= -72, detector.isFinite {
            let position = min(72, max(0, detector + 72))
            let lower = Int(position.rounded(.down))
            let before = Double(outputs[lower])
            let after = Double(outputs[min(72, lower + 1)])
            guard before.isFinite, after.isFinite else { return }
            let p = point(input: detector, output: before + (after - before) * (position - Double(lower)), in: area)
            context.fill(Path(ellipseIn: CGRect(x: p.x - 3, y: p.y - 3, width: 6, height: 6)), with: .color(.deskWarn))
        }
    }

    private func drawLabel(_ context: GraphicsContext, _ label: String, at point: CGPoint) {
        let text = Text(label).font(.system(size: 8, weight: .medium, design: .monospaced)).foregroundColor(.deskDim)
        context.draw(text, at: point)
    }
}

private struct ChannelQuickParameter: Identifiable {
    let id: String
    let title: String
    let text: String
    let position: Double
    var choices: [String] = []
    let update: (Double) -> Void
}

private struct ChannelQuickControl: View {
    @Environment(\.registerFineAdjustment) private var registerFineAdjustment
    let control: ChannelQuickParameter

    private var position: Double { control.position.isFinite ? min(1, max(0, control.position)) : 0 }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(control.title)
                .font(.system(size: 9, weight: .semibold))
                .lineLimit(1)
                .foregroundStyle(Color.deskDim)
                .accessibilityHidden(true)

            if control.choices.isEmpty {
                Text(control.text)
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .accessibilityHidden(true)
                Slider(value: Binding(get: { position }, set: { next in
                    focus(next, step: 0.002)
                    control.update(next)
                }), in: 0...1, onEditingChanged: { if $0 { focus(position, step: 0.002) } }) {
                    Text(control.title)
                }
                .controlSize(.mini)
                .accessibilityValue(control.text)
            } else {
                Menu {
                    let last = max(1, control.choices.count - 1)
                    ForEach(control.choices.indices, id: \.self) { index in
                        Button {
                            let step = 1.0 / Double(last)
                            let next = Double(index) * step
                            focus(next, step: step)
                            control.update(next)
                        } label: {
                            if Int((position * Double(last)).rounded()) == index {
                                Label(control.choices[index], systemImage: "checkmark")
                            } else {
                                Text(control.choices[index])
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(control.text).lineLimit(1).minimumScaleFactor(0.75)
                        Image(systemName: "chevron.down").font(.system(size: 7, weight: .bold))
                    }
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .frame(maxWidth: .infinity, minHeight: 29, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .accessibilityLabel(control.title)
                .accessibilityValue(control.text)
            }
        }
        .padding(.horizontal, 7)
        .frame(maxWidth: 132, minHeight: 46, maxHeight: 46, alignment: .center)
        .background(Color.deskControl, in: RoundedRectangle(cornerRadius: 6))
    }

    private func focus(_ position: Double, step: Double) {
        registerFineAdjustment(FineAdjustment(title: control.title, range: 0...1, step: step,
                                              apply: control.update, value: position))
    }
}

private struct FineAdjustment {
    let title: String
    let range: ClosedRange<Double>
    let step: Double
    let apply: (Double) -> Void
    var value: Double
}

private struct FineAdjustmentKey: EnvironmentKey {
    static let defaultValue: (FineAdjustment?) -> Void = { _ in }
}

private extension EnvironmentValues {
    var registerFineAdjustment: (FineAdjustment?) -> Void {
        get { self[FineAdjustmentKey.self] }
        set { self[FineAdjustmentKey.self] = newValue }
    }
}

private struct FineAdjustKey: View {
    @Binding var adjustment: FineAdjustment?
    @State private var lastStep = 0

    var body: some View {
        VStack(spacing: 2) {
            Image(systemName: "dial.medium")
                .font(.system(size: 21, weight: .medium))
            Text("FINE").font(.system(size: 8, weight: .bold, design: .monospaced))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(adjustment == nil ? Color.deskDim.opacity(0.45) : Color.deskAccent)
        .background(Color.deskControl, in: RoundedRectangle(cornerRadius: 6))
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 1)
            .onChanged {
                let step = Int((-$0.translation.height / 5).rounded(.towardZero))
                adjust(steps: step - lastStep)
                lastStep = step
            }
            .onEnded { _ in lastStep = 0 })
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(adjustment.map { "Fine adjust \($0.title)" } ?? "Fine adjust")
        .accessibilityHint(adjustment == nil ? "Touch a screen control to select a parameter" : "Drag up or down to adjust")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: adjust(steps: 1)
            case .decrement: adjust(steps: -1)
            @unknown default: break
            }
        }
    }

    private func adjust(steps: Int) {
        guard steps != 0, var target = adjustment else { return }
        let next = min(target.range.upperBound, max(target.range.lowerBound, target.value + Double(steps) * target.step))
        guard next != target.value else { return }
        target.value = next
        adjustment = target
        target.apply(next)
    }
}

private struct DeskSlider: View {
    @Environment(\.registerFineAdjustment) private var registerFineAdjustment
    let title: String
    let value: Double
    let range: ClosedRange<Double>
    let display: String
    let update: (Double) -> Void

    init(_ title: String, value: Double, range: ClosedRange<Double>, display: String, update: @escaping (Double) -> Void) {
        self.title = title
        self.value = value
        self.range = range
        self.display = display
        self.update = update
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack {
                Text(title).font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                Spacer()
                Text(display)
                    .font(.system(.caption, design: .monospaced)).monospacedDigit()
                    .foregroundStyle(Color.deskAccent)
            }
            if range.lowerBound < range.upperBound {
                Slider(value: Binding(get: { boundedValue }, set: { next in
                    focus(next)
                    update(next)
                }), in: range, onEditingChanged: { if $0 { focus(boundedValue) } }) { Text(title) }
                    .frame(minHeight: 36)
                    .accessibilityValue(display)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var boundedValue: Double {
        min(range.upperBound, max(range.lowerBound, value.isFinite ? value : range.lowerBound))
    }

    private func focus(_ value: Double) {
        registerFineAdjustment(FineAdjustment(title: title, range: range, step: (range.upperBound - range.lowerBound) * 0.002,
                                              apply: update, value: value))
    }
}

private struct ParameterEditor: View {
    @Environment(\.registerFineAdjustment) private var registerFineAdjustment
    let parameter: MixerParameter
    let update: (Double) -> Void

    var body: some View {
        Group {
            if !parameter.choices.isEmpty {
                let last = max(1, parameter.choices.count - 1)
                Picker(parameter.name, selection: Binding(get: { Int((position * Double(last)).rounded()) }, set: {
                    let step = 1.0 / Double(last)
                    let next = Double($0) * step
                    registerFineAdjustment(FineAdjustment(title: parameter.name, range: 0...1, step: step, apply: update, value: next))
                    update(next)
                })) {
                    ForEach(parameter.choices.indices, id: \.self) { index in
                        Text(parameter.choices[index]).tag(index)
                    }
                }
                .pickerStyle(.menu)
                .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            } else {
                DeskSlider(parameter.name, value: position, range: parameter.min == parameter.max ? 0...0 : 0...1,
                           display: parameter.valueText.isEmpty ? parameter.value.formatted(.number.precision(.fractionLength(1))) : parameter.valueText,
                           update: update)
            }
        }
        .padding(10)
        .background(Color.deskControl, in: RoundedRectangle(cornerRadius: 8))
    }

    private var position: Double {
        parameter.position.isFinite ? min(1, max(0, parameter.position)) : 0
    }
}

@MainActor
private struct EffectsPanel: View {
    @ObservedObject var model: MixerModel
    @Binding var selectedSlot: Int
    let displayOnly: Bool
    let focused: Bool
    let onSpill: (Int) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(focused ? "Effect Parameters" : "Effects Rack").font(.largeTitle.bold())
                if !focused { rackSlots }

                if let slot = model.fxSlots.first(where: { $0.id == selectedSlot }) {
                    effectEditor(slot)
                }
            }
            .frame(maxWidth: 1000)
            .padding(displayOnly ? 12 : 22)
            .frame(maxWidth: .infinity)
        }
    }

    private var rackSlots: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 8)], spacing: 8) {
            ForEach(model.fxSlots) { slot in
                Button { selectedSlot = slot.id } label: {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 5) {
                            Circle().fill(slot.bypassed ? Color.deskDim : Color.deskAccent)
                                .frame(width: 6, height: 6)
                                .accessibilityHidden(true)
                            Text("FX \(slot.id + 1)")
                                .font(.system(.caption2, design: .monospaced).weight(.bold))
                                .foregroundStyle(Color.deskDim)
                        }
                        Text(slot.name).font(.subheadline.weight(.semibold)).lineLimit(2, reservesSpace: true)
                    }
                    .padding(9)
                    .frame(maxWidth: .infinity, minHeight: 65, alignment: .leading)
                    .background(selectedSlot == slot.id ? Color.deskAccent.opacity(0.14) : Color.deskPanel,
                                in: RoundedRectangle(cornerRadius: 8))
                    .overlay {
                        RoundedRectangle(cornerRadius: 8).strokeBorder(
                            selectedSlot == slot.id ? Color.deskAccent.opacity(0.55) : Color.deskLine, lineWidth: 1)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selectedSlot == slot.id ? .isSelected : [])
            }
        }
    }

    private func effectEditor(_ slot: MixerFXSlot) -> some View {
        DeskSection("FX \(slot.id + 1) · \(slot.name)") {
            HStack {
                Picker("Effect", selection: Binding(get: { slot.model }, set: { model.setFXModel(slot: slot.id, model: $0) })) {
                    ForEach(model.fxModels(slot: slot.id)) { effect in Text(effect.name).tag(effect.id) }
                }
                .pickerStyle(.menu)

                Spacer()

                if slot.model > 1 || focused {
                    Button(displayOnly ? (focused ? "Show Rack" : "Focus FX") : "FX Spill") { onSpill(slot.id) }
                        .buttonStyle(DeskButton(selected: focused || model.surfaceSpillTarget == .fx(slot.id), horizontal: 8))
                }

                if slot.users > 0 {
                    Text(slot.users == 1 ? "1 insert" : "\(slot.users) inserts")
                        .font(.caption.weight(.semibold)).foregroundStyle(Color.deskDim)
                }

                Toggle("Bypass", isOn: Binding(get: { slot.bypassed }, set: { model.setFXBypass(slot: slot.id, bypassed: $0) }))
                    .fixedSize()
            }

            let parameters = model.fxParameters(slot: slot.id)
            if parameters.isEmpty {
                Text("Choose a built-in effect, then assign this slot under a channel’s Inserts.")
                    .font(.callout).foregroundStyle(Color.deskDim)
            } else {
                HStack(spacing: 15) {
                    DeskSlider("Mix", value: slot.mix, range: 0...100, display: "\(Int(slot.mix.rounded()))%") {
                        model.setFXMix(slot: slot.id, mix: $0)
                    }
                    MeterPair(left: slot.levelLeft, right: slot.levelRight).frame(height: 65)
                        .accessibilityHidden(true)
                }

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 196), spacing: 10)], spacing: 10) {
                    ForEach(parameters) { parameter in
                        ParameterEditor(parameter: parameter) {
                            model.setFXParameterPosition(slot: slot.id, parameter: parameter.id, position: $0)
                        }
                    }
                }
            }
        }
    }
}

@MainActor
private struct RecorderPanel: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Recorder").font(.largeTitle.bold())
                DeskSection("Multitrack") {
                    HStack {
                        Text("00:00:00")
                            .font(.system(size: 42, weight: .semibold, design: .monospaced))
                        Spacer()
                        Button {} label: { Label("Start Recording", systemImage: "record.circle.fill") }
                            .buttonStyle(DeskButton(color: .deskMute))
                            .disabled(true)
                    }
                    Text("Recording is unavailable in the UI preview.")
                        .foregroundStyle(Color.deskDim)
                }
            }
            .frame(maxWidth: 800)
            .padding(22)
            .frame(maxWidth: .infinity)
        }
    }
}

@MainActor
private struct SurfaceMetersPanel: View {
    @ObservedObject var model: MixerModel
    let selectedStrip: StripID?
    @State private var selected: MeterGroup?
    @State private var showingRta = false
    @State private var rtaSource: StripID?

    private enum MeterGroup: Int, CaseIterable, Identifiable {
        case input = 0, aux, bus, main, matrix

        var id: Self { self }

        var title: String {
            switch self {
            case .input: "Inputs"
            case .aux: "Aux"
            case .bus: "Buses"
            case .main: "Mains"
            case .matrix: "Matrices"
            }
        }
    }

    private let columns = [GridItem(.adaptive(minimum: 128, maximum: 225), spacing: 6)]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(showingRta ? "Real-time analyser" : "Meters")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Circle().fill(model.audioRunning ? Color.deskAccent : Color.deskDim)
                    .frame(width: 6, height: 6)
                    .accessibilityHidden(true)
                Text(meterStatus)
                    .font(.caption)
                    .foregroundStyle(Color.deskDim)
            }

            ScrollView(.horizontal) {
                HStack(spacing: 5) {
                    Button("RTA") { showingRta = true }
                        .buttonStyle(DeskButton(selected: showingRta, horizontal: 9))
                        .accessibilityLabel("Real-time analyser")
                        .accessibilityAddTraits(showingRta ? .isSelected : [])
                    filter("All", group: nil)
                    ForEach(MeterGroup.allCases) { group in
                        filter(group.title, group: group)
                    }
                }
            }
            .scrollIndicators(.hidden)

            if showingRta {
                SurfaceRtaPanel(model: model, source: resolvedRtaSource?.id, scope: .meters, enabled: true) {
                    sourcePicker
                }
                .frame(maxHeight: .infinity)
            } else {
                meterGroups
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var followedStrip: MixerStrip? {
        model.strips.first { $0.id == selectedStrip }
            ?? model.strips.first { $0.id.kind == MeterGroup.input.rawValue && $0.input > 0 }
            ?? model.strips.first
    }

    private var resolvedRtaSource: MixerStrip? {
        model.strips.first { $0.id == rtaSource } ?? followedStrip
    }

    private var meterStatus: String {
        guard model.audioRunning else { return "Audio stopped" }
        return showingRta && resolvedRtaSource?.stereo == true ? "Live · Mono sum · dBFS" : "Live · dBFS"
    }

    private var sourcePicker: some View {
        Picker("RTA source", selection: Binding(
            get: { resolvedRtaSource?.id == rtaSource ? rtaSource : nil },
            set: { rtaSource = $0 }
        )) {
            Text(followedStrip.map { "Follow selection (\(stripTitle($0)))" } ?? "Follow selection")
                .tag(nil as StripID?)
            ForEach(MeterGroup.allCases) { group in
                Section(group.title) {
                    ForEach(model.strips.filter { $0.id.kind == group.rawValue }) { strip in
                        Text(stripTitle(strip)).tag(Optional(strip.id))
                    }
                }
            }
        }
        .pickerStyle(.menu)
        .lineLimit(1)
        .font(.caption.weight(.semibold))
    }

    private var meterGroups: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 10) {
                let groups: [MeterGroup] = selected.map { [$0] } ?? [.main, .bus, .input, .aux, .matrix]
                ForEach(groups) { group in
                    let strips = model.strips.filter { $0.id.kind == group.rawValue }
                    if !strips.isEmpty {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(group.title)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Color.deskDim)
                                .accessibilityAddTraits(.isHeader)
                            LazyVGrid(columns: columns, spacing: 6) {
                                ForEach(strips) { strip in SurfacePeakMeter(strip: strip) }
                            }
                        }
                    } else if selected == group {
                        Text("No \(group.title.lowercased()) in this show.")
                            .font(.callout)
                            .foregroundStyle(Color.deskDim)
                    }
                }
            }
        }
    }

    private func filter(_ title: String, group: MeterGroup?) -> some View {
        let active = !showingRta && selected == group
        return Button(title) {
            showingRta = false
            selected = group
        }
        .buttonStyle(DeskButton(selected: active, horizontal: 9))
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}

private struct EqualizerBand: Identifiable {
    let id: String
    let gain: MixerParameter
    let frequency: MixerParameter
    let q: MixerParameter
    let shape: MixerParameter?

    var label: String { id.uppercased() }
    var title: String {
        switch id {
        case "l": "Low band"
        case "h": "High band"
        default: "Band \(id)"
        }
    }
    var parameters: [MixerParameter] { [frequency, gain, q] + (shape.map { [$0] } ?? []) }
}

private struct EqualizerGraphEditing {
    let bands: [EqualizerBand]
    let selected: String
    let enabled: Bool
    let select: (String) -> Void
    let move: (EqualizerBand, Double, Double) -> Void
}

@MainActor
private struct ChannelResponseView: View {
    @ObservedObject var model: MixerModel
    let source: StripID
    let scope: MixerRtaScope
    var equalizer: EqualizerGraphEditing?
    @State private var showingRta = false

    var body: some View {
        SurfaceRtaPanel(model: model, source: source, scope: scope, enabled: showingRta, equalizer: equalizer) {
            Button("RTA") { showingRta.toggle() }
                .buttonStyle(DeskButton(selected: showingRta, horizontal: 9))
                .accessibilityLabel("Show real-time spectrum")
                .accessibilityAddTraits(showingRta ? .isSelected : [])
        }
        .frame(height: 148)
    }
}

@MainActor
private struct SurfaceRtaPanel<Controls: View>: View {
    @ObservedObject var model: MixerModel
    let source: StripID?
    let scope: MixerRtaScope
    let enabled: Bool
    var equalizer: EqualizerGraphEditing?
    @ViewBuilder let controls: () -> Controls

    @State private var tap = 0

    var body: some View {
        let plot = SpectrumPlot(frequencies: model.rtaFrequencies, frame: nil,
                                curve: source.map { model.frequencyResponse($0, scope: scope) } ?? [],
                                maxFrequency: 20_000,
                                showSpectrumScale: enabled)
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 8) {
                controls()
                if enabled {
                    Picker("Analysis tap", selection: $tap) {
                        if scope == .meters {
                            Text("Input").tag(0)
                            Text("After EQ").tag(1)
                            Text("After fader").tag(2)
                        } else {
                            Text(scope == .equalizer ? "Before EQ" : "Before filter").tag(0)
                            Text(scope == .equalizer ? "After EQ" : "After filter").tag(1)
                        }
                    }
                    .pickerStyle(.menu)
                    .font(.caption.weight(.semibold))
                    if scope == .equalizer {
                        Button("Freeze") {}
                            .buttonStyle(DeskButton(horizontal: 8))
                            .disabled(true)
                    }
                }
                Spacer(minLength: 0)
                if !plot.curve.isEmpty {
                    legend(scope == .equalizer ? "EQ response" : "Filter response", color: .deskWarn)
                }
                if enabled {
                    legend("Peak hold", color: .deskSend)
                }
            }
            ZStack {
                plot
                if enabled {
                    Text(source == nil ? "Select a channel or mix." : "Live spectrum is unavailable in the UI preview.")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.deskText)
                        .padding(6)
                        .background(Color.deskPanel, in: RoundedRectangle(cornerRadius: 5))
                        .allowsHitTesting(false)
                }
                if let equalizer { EqualizerBandHandles(plot: plot, editing: equalizer) }
            }
        }
    }

    private func legend(_ title: String, color: Color) -> some View {
        Label(title, systemImage: "minus")
            .font(.caption2.weight(.semibold))
            .foregroundStyle(color)
            .lineLimit(1)
    }


}

private struct EqualizerBandHandles: View {
    let plot: SpectrumPlot
    let editing: EqualizerGraphEditing
    @State private var dragAnchor: CGPoint?
    private let plotSpace = "equalizerPlot"

    var body: some View {
        GeometryReader { geometry in
            let area = plot.plotArea(in: geometry.size)
            if area.width > 0, area.height > 0, plot.maxFrequency > 20 {
                ZStack {
                    ForEach(editing.bands) { band in
                        let frequency = min(plot.maxFrequency, max(20, band.frequency.value))
                        let point = CGPoint(x: plot.xPosition(frequency, in: area), y: plot.responseY(band.gain.value, in: area))
                        let selected = band.id == editing.selected
                        node(band, selected: selected)
                            .contentShape(Rectangle())
                            .highPriorityGesture(DragGesture(minimumDistance: 0, coordinateSpace: .named(plotSpace))
                                .onChanged { event in
                                    if dragAnchor == nil {
                                        dragAnchor = point
                                        editing.select(band.id)
                                    }
                                    guard let anchor = dragAnchor,
                                          hypot(event.translation.width, event.translation.height) > 1.5 else { return }
                                    let moved = CGPoint(x: anchor.x + event.translation.width, y: anchor.y + event.translation.height)
                                    let x = min(1, max(0, Double((moved.x - area.minX) / area.width)))
                                    let y = min(1, max(0, Double((moved.y - area.minY) / area.height)))
                                    editing.move(band, 20 * pow(plot.maxFrequency / 20, x), plot.responseRange * (1 - 2 * y))
                                }
                                .onEnded { _ in dragAnchor = nil })
                            .position(point)
                            .zIndex(selected ? 1 : 0)
                    }
                }
                .coordinateSpace(name: plotSpace)
            }
        }
        .accessibilityHidden(true)
    }

    private func node(_ band: EqualizerBand, selected: Bool) -> some View {
        Text(band.label)
            .font(.system(size: 11, weight: .bold, design: .monospaced))
            .foregroundStyle(selected ? Color.desk : Color.deskText)
            .frame(width: 26, height: 26)
            .background(selected ? Color.deskAccent : Color.deskPanel, in: Circle())
            .overlay { Circle().strokeBorder(selected ? Color.deskAccent : Color.deskDim, lineWidth: 1) }
            .opacity(editing.enabled ? 1 : 0.68)
            .frame(width: 38, height: 42)
    }
}

private struct SpectrumPlot: View {
    let frequencies: [Double]
    let frame: MixerRtaFrame?
    let curve: [Double]
    let maxFrequency: Double
    let showSpectrumScale: Bool
    var responseRange: Double = 18

    var body: some View {
        Canvas { context, size in
            let area = plotArea(in: size)
            guard area.width > 0, area.height > 0, maxFrequency > 20 else { return }
            drawGrid(context, area: area)
            drawBands(context, area: area)
            drawCurve(context, area: area)
        }
        .background(Color.desk, in: RoundedRectangle(cornerRadius: 7))
        .overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(Color.deskLine, lineWidth: 1) }
        .accessibilityLabel(showSpectrumScale ? "Frequency spectrum in dBFS" : "Frequency response in decibels")
    }

    func plotArea(in size: CGSize) -> CGRect {
        let left: CGFloat = showSpectrumScale ? 33 : 8
        let right: CGFloat = curve.isEmpty ? 12 : 29
        return CGRect(x: left, y: 15, width: size.width - left - right, height: size.height - 33)
    }

    private func drawGrid(_ context: GraphicsContext, area: CGRect) {
        let ticks: [(Double, String)] = [(20, "20"), (50, "50"), (100, "100"), (200, "200"), (500, "500"),
                                         (1_000, "1k"), (2_000, "2k"), (5_000, "5k"), (10_000, "10k"), (20_000, "20k")]
        for (hz, title) in ticks where hz <= maxFrequency {
            if area.width < 350 && [50, 200, 2_000, 10_000].contains(hz) { continue }
            let x = xPosition(hz, in: area)
            gridLine(context, from: CGPoint(x: x, y: area.minY), to: CGPoint(x: x, y: area.maxY))
            drawLabel(context, title, at: CGPoint(x: x, y: area.maxY + 8))
        }
        let responseMarks = [Int(responseRange), 0, -Int(responseRange)]
        let marks = showSpectrumScale ? [0, -30, -60, -90] : responseMarks
        for value in marks {
            let y = showSpectrumScale ? spectrumY(Double(value), in: area) : responseY(Double(value), in: area)
            gridLine(context, from: CGPoint(x: area.minX, y: y), to: CGPoint(x: area.maxX, y: y))
            if showSpectrumScale { drawLabel(context, String(value), at: CGPoint(x: area.minX - 13, y: y)) }
        }
        drawLabel(context, "Hz", at: CGPoint(x: area.midX, y: area.minY - 7))
        if showSpectrumScale {
            drawLabel(context, "dBFS", at: CGPoint(x: area.minX - 15, y: area.minY - 7))
        }
        if !curve.isEmpty {
            drawLabel(context, "dB", at: CGPoint(x: area.maxX + 13, y: area.minY - 7), color: .deskWarn)
            for value in responseMarks {
                let y = responseY(Double(value), in: area)
                drawLabel(context, value > 0 ? "+\(value)" : String(value),
                          at: CGPoint(x: area.maxX + 13, y: y), color: .deskWarn)
            }
        }
    }

    private func drawBands(_ context: GraphicsContext, area: CGRect) {
        guard let frame else { return }
        let barWidth = max(1, area.width * log(2) / (12 * log(maxFrequency / 20)) - 1)
        var bands = Path()
        var peaks = Path()
        for (index, hz) in frequencies.enumerated() where hz <= maxFrequency {
            guard frame.levels.indices.contains(index), frame.peaks.indices.contains(index) else { break }
            let x = xPosition(hz, in: area) - barWidth / 2
            let level = Double(frame.levels[index])
            let peak = Double(frame.peaks[index])
            if level.isFinite, level > -90 {
                let y = spectrumY(level, in: area)
                bands.addRect(CGRect(x: x, y: y, width: barWidth, height: area.maxY - y))
            }
            if peak.isFinite, peak > -90 {
                let y = spectrumY(peak, in: area)
                peaks.addRect(CGRect(x: x, y: y, width: barWidth, height: 1))
            }
        }
        context.fill(bands, with: .color(.deskAccent.opacity(0.78)))
        context.fill(peaks, with: .color(.deskSend))
    }

    private func drawCurve(_ context: GraphicsContext, area: CGRect) {
        guard !curve.isEmpty else { return }
        let midline = responseY(0, in: area)
        gridLine(context, from: CGPoint(x: area.minX, y: midline), to: CGPoint(x: area.maxX, y: midline))
        let points = zip(frequencies, curve).filter { hz, db in hz <= maxFrequency && db.isFinite }
        guard let first = points.first else { return }
        var path = Path()
        path.move(to: CGPoint(x: area.minX, y: responseY(first.1, in: area)))
        for (hz, db) in points {
            path.addLine(to: CGPoint(x: xPosition(hz, in: area), y: responseY(db, in: area)))
        }
        if let last = points.last {
            path.addLine(to: CGPoint(x: area.maxX, y: responseY(last.1, in: area)))
        }
        context.stroke(path, with: .color(.deskWarn), lineWidth: 1.7)
    }

    private func gridLine(_ context: GraphicsContext, from start: CGPoint, to end: CGPoint) {
        var line = Path()
        line.move(to: start)
        line.addLine(to: end)
        context.stroke(line, with: .color(.deskLine), lineWidth: 0.7)
    }

    private func drawLabel(_ context: GraphicsContext, _ text: String, at point: CGPoint, color: Color = .deskDim) {
        context.draw(Text(text).font(.system(size: 9, weight: .medium, design: .monospaced)).foregroundColor(color), at: point)
    }

    func xPosition(_ frequency: Double, in area: CGRect) -> CGFloat {
        area.minX + area.width * log(frequency / 20) / log(maxFrequency / 20)
    }

    private func spectrumY(_ db: Double, in area: CGRect) -> CGFloat {
        area.minY + area.height * min(1, max(0, -db / 90))
    }

    func responseY(_ db: Double, in area: CGRect) -> CGFloat {
        area.minY + area.height * min(1, max(0, (responseRange - db) / (2 * responseRange)))
    }
}

private struct SurfacePeakMeter: View {
    let strip: MixerStrip

    private var left: Double { meterDb(strip.levelLeft) }
    private var right: Double { meterDb(strip.levelRight) }
    private var peak: Double { strip.stereo ? max(left, right) : left }

    private var reading: String {
        peak <= -80 ? "−∞" : peak.formatted(.number.precision(.fractionLength(1)))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 4) {
                Text(stripTag(strip))
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(Color.deskDim)
                Text(strip.name)
                    .font(.system(size: 11, weight: .semibold))
                    .lineLimit(1)
                Spacer(minLength: 0)
                Text(reading)
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(peak <= -80 ? Color.deskDim : signalColor(peak))
                    .fixedSize(horizontal: true, vertical: false)
            }

            Canvas { context, size in
                let levels = strip.stereo ? [left, right] : [left]
                for (side, db) in levels.enumerated() {
                    let y: CGFloat = strip.stereo ? CGFloat(side) * 5 : 2.5
                    let bar = CGRect(x: 0, y: y, width: size.width, height: 3)
                    context.fill(Path(roundedRect: bar, cornerRadius: 1.5), with: .color(.desk))
                    let fraction = min(1, max(0, (db + 60) / 60))
                    if fraction > 0 {
                        let level = CGRect(x: 0, y: y, width: size.width * fraction, height: 3)
                        context.fill(Path(roundedRect: level, cornerRadius: 1.5), with: .color(signalColor(db)))
                    }
                }
            }
            .frame(height: 8)
        }
        .padding(7)
        .background(Color.deskControl, in: RoundedRectangle(cornerRadius: 7))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(stripTag(strip)), \(strip.name)")
        .accessibilityValue(peak <= -80 ? "No signal" : "Peak \(reading) dBFS")
    }

    private func meterDb(_ value: Double) -> Double { value.isFinite ? max(-80, value) : -80 }

    private func signalColor(_ value: Double) -> Color {
        if value >= 0 { return .deskMute }
        if value >= -12 { return .deskWarn }
        return .deskAccent
    }
}

@MainActor
private struct GroupPanel: View {
    @ObservedObject var model: MixerModel
    @Binding var selectedKind: Int
    @Binding var selectedID: GroupID?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Groups").font(.largeTitle.bold())
                HStack(spacing: 8) {
                    Button("DCAs") { selectedKind = 0; selectedID = nil }
                        .buttonStyle(DeskButton(selected: selectedKind == 0))
                    Button("Mute Groups") { selectedKind = 1; selectedID = nil }
                        .buttonStyle(DeskButton(selected: selectedKind == 1))
                }

                let available = model.groups.filter { $0.id.kind == selectedKind }
                let current = available.first(where: { $0.id == selectedID }) ?? available.first
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 8)], spacing: 8) {
                    ForEach(available) { group in
                        Button { selectedID = group.id } label: {
                            VStack(alignment: .leading, spacing: 5) {
                                Text(groupTag(group.id))
                                    .font(.system(.caption2, design: .monospaced).weight(.bold))
                                    .foregroundStyle(group.muted ? Color.deskMute : Color.deskDim)
                                Text(group.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
                            .padding(.horizontal, 9)
                            .background(current?.id == group.id ? Color.deskAccent.opacity(0.14) : Color.deskPanel,
                                        in: RoundedRectangle(cornerRadius: 8))
                            .overlay {
                                RoundedRectangle(cornerRadius: 8).strokeBorder(
                                    current?.id == group.id ? Color.deskAccent.opacity(0.55) : Color.deskLine, lineWidth: 1)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(current?.id == group.id ? .isSelected : [])
                        .accessibilityValue(group.muted ? "Muted" : "Unmuted")
                    }
                }

                if let current { GroupEditor(model: model, group: current).id(current.id) }
            }
            .frame(maxWidth: 1000)
            .padding(22)
            .frame(maxWidth: .infinity)
        }
    }
}

private func groupTag(_ id: GroupID) -> String {
    "\(id.kind == 0 ? "DCA" : "MUTE GROUP") \(id.index + 1)"
}

@MainActor
private struct GroupEditor: View {
    @ObservedObject var model: MixerModel
    let group: MixerGroup
    @State private var draftName = ""
    @State private var search = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            DeskSection(group.name) {
                HStack(spacing: 12) {
                    TextField("Group name", text: $draftName)
                        .textFieldStyle(.roundedBorder)
                        .submitLabel(.done)
                        .onSubmit(rename)
                    Button("Rename", action: rename)
                        .buttonStyle(DeskButton())
                        .disabled(draftName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || draftName == group.name)
                }

                HStack(spacing: 10) {
                    Button("Mute") { model.setGroupMute(group.id, !group.muted) }
                        .buttonStyle(DeskButton(color: .deskMute, selected: group.muted))
                    if group.id.kind == 0 {
                        Button("Solo") { model.setGroupSolo(group.id, !group.solo) }
                            .buttonStyle(DeskButton(color: .deskWarn, selected: group.solo))
                        DeskSlider("DCA fader", value: group.fader, range: -90...10, display: faderText(group.fader)) {
                            model.setGroupFader(group.id, $0 <= -90 ? -144 : $0)
                        }
                    }
                }
            }

            DeskSection("Members") {
                TextField("Find a channel or bus", text: $search).textFieldStyle(.roundedBorder)
                let visible = model.strips.filter {
                    search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) || stripTag($0).localizedCaseInsensitiveContains(search)
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 185), spacing: 8)], spacing: 8) {
                    ForEach(visible) { strip in
                        let included = model.isMember(strip.id, of: group.id)
                        Button { model.setMembership(strip.id, group: group.id, enabled: !included) } label: {
                            HStack(spacing: 8) {
                                Image(systemName: included ? "checkmark.square.fill" : "square")
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(stripTag(strip)).font(.system(.caption2, design: .monospaced))
                                    Text(strip.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                                }
                                Spacer(minLength: 0)
                            }
                            .foregroundStyle(included ? Color.deskAccent : Color.deskDim)
                            .padding(.horizontal, 9)
                            .frame(minHeight: 44)
                            .background(Color.deskControl, in: RoundedRectangle(cornerRadius: 7))
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(included ? .isSelected : [])
                    }
                }
            }
        }
        .onAppear { draftName = group.name }
        .onChange(of: group.name) { name in draftName = name }
    }

    private func rename() {
        let name = draftName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        model.setGroupName(group.id, name)
    }
}

@MainActor
private struct ShowPanel: View {
    @ObservedObject var model: MixerModel
    @State private var sceneName = ""
    @State private var pendingAction: PendingAction?
    @State private var confirmingAction = false
    @State private var scopeRequest: ScopeRequest?

    private struct ScopeRequest: Identifiable {
        let id = UUID()
        let operation: SceneScopeOperation
        let name: String
        let index: Int?
        let scope: SceneScope
    }

    private struct PendingAction {
        let index: Int
        let name: String
        let action: SceneAction
    }

    private enum SceneAction {
        case recall, update, delete

        var title: String {
            switch self {
            case .recall: "Recall Scene"
            case .update: "Update Scene"
            case .delete: "Delete Scene"
            }
        }

        var detail: String {
            switch self {
            case .recall: "Recalling a scene applies its saved mixer settings."
            case .update: "Replace this scene’s settings with the current mix?"
            case .delete: "Delete this scene from the current show?"
            }
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Show & Scenes").font(.largeTitle.bold())
                DeskSection(model.showName) {
                    HStack(spacing: 12) {
                        Button {} label: { Label("Open Show", systemImage: "folder") }
                            .buttonStyle(DeskButton())
                        Button {} label: { Label("Export Show", systemImage: "square.and.arrow.up") }
                            .buttonStyle(DeskButton())
                    }
                    .disabled(true)
                    Text("Scene edits are kept for this preview session.")
                        .foregroundStyle(Color.deskDim)
                }

                DeskSection("Scenes") {
                    HStack(spacing: 12) {
                        TextField("New scene name", text: $sceneName)
                            .textFieldStyle(.roundedBorder)
                            .submitLabel(.done)
                            .onSubmit(storeScene)
                        Button("Store Scene", action: storeScene)
                            .buttonStyle(DeskButton())
                            .disabled(cleanSceneName.isEmpty)
                        Button("Store with Scope") {
                            scopeRequest = ScopeRequest(operation: .store, name: cleanSceneName, index: nil, scope: .all)
                        }
                        .buttonStyle(DeskButton())
                        .disabled(cleanSceneName.isEmpty)
                    }

                    if model.scenes.isEmpty {
                        Text("Store a scene to recall the current mix later.")
                            .foregroundStyle(Color.deskDim)
                    }

                    ForEach(Array(model.scenes.enumerated()), id: \.offset) { index, name in
                        Divider().overlay(Color.deskLine)
                        HStack {
                            Text("\(index + 1)").font(.system(.caption, design: .monospaced)).foregroundStyle(Color.deskDim)
                                .frame(width: 30, alignment: .leading)
                            Text(name).font(.body.weight(.semibold))
                            Spacer()
                            Button("Recall") { prepare(.recall, index: index, name: name) }
                                .buttonStyle(DeskButton(color: .deskWarn))
                                .accessibilityLabel("Recall \(name)")
                            Menu {
                                Button("Update from Current Mix") { prepare(.update, index: index, name: name) }
                                if model.sceneInfo(index)?.kind == .snapshot {
                                    Button("Edit Recall Scope") { prepareScope(.edit, index: index, name: name) }
                                    Button("Partial Recall") { prepareScope(.recall, index: index, name: name) }
                                    Button("Partial Update") { prepareScope(.update, index: index, name: name) }
                                }
                                Button("Delete Scene", role: .destructive) { prepare(.delete, index: index, name: name) }
                            } label: {
                                Image(systemName: "ellipsis")
                                    .font(.headline)
                                    .frame(width: 44, height: 44)
                            }
                            .accessibilityLabel("Options for \(name)")
                        }
                    }
                }
            }
            .frame(maxWidth: 880)
            .padding(22)
            .frame(maxWidth: .infinity)
        }
        .confirmationDialog(pendingAction?.name ?? "Scene", isPresented: $confirmingAction, titleVisibility: .visible,
                            presenting: pendingAction) { request in
            Button(request.action.title, role: request.action == .delete ? .destructive : nil) {
                guard model.scenes.indices.contains(request.index), model.scenes[request.index] == request.name else { return }
                switch request.action {
                case .recall: model.recallScene(request.index)
                case .update: model.updateScene(request.index)
                case .delete: model.deleteScene(request.index)
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: { request in Text(request.action.detail) }
        .sheet(item: $scopeRequest) { request in
            SceneScopeEditor(operation: request.operation, name: request.name, initialScope: request.scope,
                             strips: model.strips, groups: model.groups, fxSlots: model.fxSlots) { scope, ignoreGlobalSafes in
                applyScope(request, scope: scope, ignoreGlobalSafes: ignoreGlobalSafes)
            }
        }
    }


    private func prepare(_ action: SceneAction, index: Int, name: String) {
        pendingAction = PendingAction(index: index, name: name, action: action)
        confirmingAction = true
    }

    private func storeScene() {
        let name = cleanSceneName
        guard !name.isEmpty else { return }
        model.addScene(name)
        sceneName = ""
    }

    private var cleanSceneName: String { sceneName.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func prepareScope(_ operation: SceneScopeOperation, index: Int, name: String) {
        let scope = operation == .edit ? model.sceneScope(index) : model.partialSceneScope()
        guard let scope else { return }
        scopeRequest = ScopeRequest(operation: operation, name: name, index: index, scope: scope)
    }

    private func applyScope(_ request: ScopeRequest, scope: SceneScope, ignoreGlobalSafes: Bool) {
        if request.operation == .store {
            model.addScene(request.name, scope: scope)
            sceneName = ""
        } else if let index = request.index, let current = model.sceneInfo(index),
                  current.name == request.name, current.kind == .snapshot {
            switch request.operation {
            case .store: break
            case .edit: model.setSceneScope(scope, for: index)
            case .recall: model.recallScene(index, scope: scope, ignoreGlobalSafes: ignoreGlobalSafes)
            case .update: model.updateScene(index, scope: scope)
            }
        } else {
            model.notice = "This scene changed. Reopen its scope to continue."
        }
        scopeRequest = nil
    }
}



private enum SceneScopeOperation: Equatable {
    case store, edit, recall, update

    var title: String {
        switch self {
        case .store: "Store with Scope"
        case .edit: "Edit Recall Scope"
        case .recall: "Partial Recall"
        case .update: "Partial Update"
        }
    }

    var actionTitle: String {
        switch self {
        case .store: "Store Scene"
        case .edit: "Save Scope"
        case .recall: "Recall Selection"
        case .update: "Update Selection"
        }
    }

    var detail: String {
        switch self {
        case .store: "Store the current mix and choose which settings this scene will recall."
        case .edit: "Choose which settings this scene will recall."
        case .recall: "Choose which saved settings to apply to the live mix."
        case .update: "Choose which settings to copy from the current mix into this scene."
        }
    }

    var requiresConfirmation: Bool { self == .recall || self == .update }
}

@MainActor
private struct SceneScopeEditor: View {
    @Environment(\.dismiss) private var dismiss
    let operation: SceneScopeOperation
    let name: String
    let strips: [MixerStrip]
    let groups: [MixerGroup]
    let fxSlots: [MixerFXSlot]
    let apply: (SceneScope, Bool) -> Void

    @State private var scope: SceneScope
    @State private var page = Page.contents
    @State private var stripFamily = 0
    @State private var ignoreGlobalSafes = false
    @State private var confirmingApply = false

    private enum Page: String, CaseIterable {
        case contents = "Contents", strips = "Strips", dcas = "DCAs", muteGroups = "Mute Groups", fx = "FX"
    }

    init(operation: SceneScopeOperation, name: String, initialScope: SceneScope, strips: [MixerStrip],
         groups: [MixerGroup], fxSlots: [MixerFXSlot], apply: @escaping (SceneScope, Bool) -> Void) {
        self.operation = operation
        self.name = name
        self.strips = strips
        self.groups = groups
        self.fxSlots = fxSlots
        self.apply = apply
        _scope = State(initialValue: initialScope)
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center, spacing: 8) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(name).font(.headline).lineLimit(1)
                        Text(operation.detail).font(.callout).foregroundStyle(Color.deskDim)
                    }
                    Spacer(minLength: 0)
                    Button("None") { scope = .none }.buttonStyle(DeskButton(horizontal: 8))
                    Button("All") { scope = .all }.buttonStyle(DeskButton(horizontal: 8))
                }
                .padding(.horizontal, 16)

                Picker("Scope Category", selection: $page) {
                    ForEach(Page.allCases, id: \.self) { item in Text(item.rawValue).tag(item) }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)

                ScrollView {
                    scopePage.padding(.horizontal, 16).padding(.bottom, 8)
                }
                if operation == .recall {
                    Toggle("Ignore Recall Safes", isOn: $ignoreGlobalSafes)
                        .font(.callout)
                        .padding(.horizontal, 16)
                }
                Text(summary)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Color.deskDim)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
            }
            .padding(.top, 8)
            .background(Color.desk.ignoresSafeArea())
            .navigationTitle(operation.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(operation.actionTitle) {
                        if operation.requiresConfirmation { confirmingApply = true }
                        else { apply(scope, false) }
                    }
                    .disabled(operation.requiresConfirmation && (scope.isEmpty || scope.sections.isEmpty))
                }
            }
            .confirmationDialog(operation.actionTitle, isPresented: $confirmingApply, titleVisibility: .visible) {
                Button(operation.actionTitle) { apply(scope, ignoreGlobalSafes) }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text(summary + (ignoreGlobalSafes ? "\nThis recall will bypass global and per-strip recall safes." : ""))
            }
        }
    }

    @ViewBuilder
    private var scopePage: some View {
        switch page {
        case .contents:
            DeskSection("Included Settings") {
                LazyVGrid(columns: columns, alignment: .leading, spacing: 8) {
                    ForEach(SceneScopeSection.allCases) { section in
                        Toggle(section.title, isOn: membership(section, in: $scope.sections))
                            .frame(minHeight: 44)
                    }
                }
                Toggle("Console-wide Settings", isOn: $scope.console).frame(minHeight: 44)
            }
        case .strips: stripPage
        case .dcas:
            groupPage("DCAs", detail: "DCA settings follow the Fader and Name sections.", kind: 0, selection: $scope.dcas)
        case .muteGroups:
            groupPage("Mute Groups", detail: "Mute group settings follow the Groups section.", kind: 1, selection: $scope.muteGroups)
        case .fx:
            DeskSection("FX Slots") {
                Text("FX slot settings follow the Inserts section.").font(.callout).foregroundStyle(Color.deskDim)
                LazyVGrid(columns: columns, alignment: .leading, spacing: 8) {
                    ForEach(fxSlots) { slot in
                        Toggle("FX \(slot.id + 1) · \(slot.name)", isOn: membership(slot.id, in: $scope.fxSlots))
                            .frame(minHeight: 44)
                    }
                }
            }
        }
    }

    private var stripPage: some View {
        let types = ["Channels", "Aux", "Buses", "Mains", "Matrices"]
        let visibleStrips = strips.filter { $0.id.kind == stripFamily }
        return DeskSection("Included Strips") {
            HStack(spacing: 8) {
                Text(scope.allStrips ? "All strips" : "\(scope.strips.count) selected")
                    .font(.callout).foregroundStyle(Color.deskDim)
                Spacer(minLength: 0)
                Button("Clear Strips") {
                    scope.allStrips = false
                    scope.strips.removeAll()
                }
                .buttonStyle(DeskButton(horizontal: 8))
                Button("All Strips") {
                    scope.allStrips = true
                    scope.strips.removeAll()
                }
                .buttonStyle(DeskButton(selected: scope.allStrips, horizontal: 8))
            }
            Picker("Strip Family", selection: $stripFamily) {
                ForEach(types.indices, id: \.self) { kind in Text(types[kind]).tag(kind) }
            }
            .pickerStyle(.segmented)
            LazyVGrid(columns: columns, alignment: .leading, spacing: 8) {
                ForEach(visibleStrips) { strip in
                    Toggle(stripTitle(strip), isOn: stripMembership(strip.id))
                        .lineLimit(2)
                        .frame(minHeight: 44)
                }
            }
        }
    }

    private func groupPage(_ title: String, detail: String, kind: Int, selection: Binding<Set<Int>>) -> some View {
        DeskSection(title) {
            Text(detail).font(.callout).foregroundStyle(Color.deskDim)
            LazyVGrid(columns: columns, alignment: .leading, spacing: 8) {
                ForEach(groups.filter { $0.id.kind == kind }) { group in
                    Toggle(group.name.isEmpty ? groupTag(group.id) : "\(groupTag(group.id)) · \(group.name)",
                           isOn: membership(group.id.index, in: selection))
                        .frame(minHeight: 44)
                }
            }
        }
    }

    private var columns: [GridItem] { [GridItem(.adaptive(minimum: 210), spacing: 14)] }

    private var summary: String {
        let strips = scope.allStrips ? "All strips" : "\(scope.strips.count) strips"
        return "Settings \(scope.sections.count) · \(strips) · \(scope.dcas.count) DCAs · \(scope.muteGroups.count) mute groups · \(scope.fxSlots.count) FX"
    }

    private func stripMembership(_ id: StripID) -> Binding<Bool> {
        Binding(get: { scope.allStrips || scope.strips.contains(id) }, set: { included in
            if scope.allStrips {
                scope.allStrips = false
                scope.strips = Set(strips.map(\.id))
            }
            if included { scope.strips.insert(id) }
            else { scope.strips.remove(id) }
        })
    }

    private func membership<T: Hashable>(_ value: T, in selection: Binding<Set<T>>) -> Binding<Bool> {
        Binding(get: { selection.wrappedValue.contains(value) }, set: { included in
            if included { selection.wrappedValue.insert(value) }
            else { selection.wrappedValue.remove(value) }
        })
    }
}

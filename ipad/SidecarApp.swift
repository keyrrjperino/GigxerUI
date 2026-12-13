import Combine
import SwiftUI

struct StripID: Hashable, Codable {
    let kind: Int
    let index: Int
}

enum SceneScopeSection: UInt32, CaseIterable, Identifiable, Codable {
    case name = 1, routing = 2, input = 4, gate = 8, eq = 16, dynamics = 32
    case inserts = 64, sends = 128, fader = 256, groups = 512

    var id: Self { self }

    var title: String {
        switch self {
        case .name: "Name, Color and Icon"
        case .routing: "Patching and Format"
        case .input: "Input, Filters and Delay"
        case .gate: "Gate"
        case .eq: "EQ"
        case .dynamics: "Dynamics"
        case .inserts: "Inserts and Processing Order"
        case .sends: "Sends"
        case .fader: "Fader, Pan and Mute"
        case .groups: "Groups and Tags"
        }
    }
}

struct SceneScope: Equatable, Codable {
    var sections = Set<SceneScopeSection>()
    var allStrips = false
    var strips = Set<StripID>()
    var dcas = Set<Int>()
    var muteGroups = Set<Int>()
    var fxSlots = Set<Int>()
    var console = false

    static let none = Self()
    static let all = Self(sections: Set(SceneScopeSection.allCases), allStrips: true,
                          dcas: Set(0..<16), muteGroups: Set(0..<8), fxSlots: Set(0..<16), console: true)

    var isEmpty: Bool {
        (sections.isEmpty || (!allStrips && strips.isEmpty)) && dcas.isEmpty && muteGroups.isEmpty && fxSlots.isEmpty && !console
    }
}

extension SceneScope {
    fileprivate init(_ scope: SCMobileSceneScope) {
        sections = Set(SceneScopeSection.allCases.filter { scope.sections & $0.rawValue != 0 })
        allStrips = scope.allStrips
        strips = Set(scope.strips.map { StripID(kind: $0.kind, index: $0.identifier) })
        dcas = Self.indices(in: scope.dcas)
        muteGroups = Self.indices(in: scope.muteGroups)
        fxSlots = Self.indices(in: scope.fxSlots)
        console = scope.console
    }

    fileprivate var bridgeValue: SCMobileSceneScope {
        let scope = SCMobileSceneScope()
        scope.sections = sections.reduce(UInt32(0)) { $0 | $1.rawValue }
        scope.allStrips = allStrips
        scope.strips = allStrips ? [] : strips.sorted { ($0.kind, $0.index) < ($1.kind, $1.index) }
            .map { SCMobileSceneStrip(kind: $0.kind, identifier: $0.index) }
        scope.dcas = Self.mask(for: dcas)
        scope.muteGroups = Self.mask(for: muteGroups)
        scope.fxSlots = Self.mask(for: fxSlots)
        scope.console = console
        return scope
    }

    private static func indices(in mask: UInt32) -> Set<Int> {
        Set((0..<UInt32.bitWidth).filter { mask & (UInt32(1) << $0) != 0 })
    }

    private static func mask(for indices: Set<Int>) -> UInt32 {
        indices.reduce(UInt32(0)) { mask, index in
            (0..<UInt32.bitWidth).contains(index) ? mask | (UInt32(1) << index) : mask
        }
    }
}

enum MixerSceneKind: Int {
    case unknown = -1, snapshot, snippet, clip, fxPreset, channelPreset

    var supportsScope: Bool { self == .snapshot }
    var title: String {
        switch self {
        case .snapshot: "Snapshot"
        case .snippet: "Snippet"
        case .clip: "Clip"
        case .fxPreset: "FX Preset"
        case .channelPreset: "Channel Preset"
        case .unknown: "Unknown Item"
        }
    }
}

struct MixerScene: Identifiable, Equatable {
    let id: Int
    let name: String
    let kind: MixerSceneKind
    let notes: String
    let fadeSeconds: Double
    let tag: Int
    let skip: Bool
    let link: Bool
    let snippetCount: Int
    let origin: String
    let target: String
}

enum ChannelTransferScope: UInt32, CaseIterable, Codable {
    case connection, configuration, customization, tags, input, filter, gate, dynamics, eq, delay
    case preInsert, postInsert, sends, main, fader, mute, pan

    var title: String {
        switch self {
        case .connection: "Input Patch"
        case .configuration: "Configuration"
        case .customization: "Name, Color and Icon"
        case .tags: "Tags and Groups"
        case .input: "Trim and Polarity"
        case .filter: "Filters"
        case .gate: "Gate"
        case .dynamics: "Dynamics"
        case .eq: "EQ"
        case .delay: "Input Delay"
        case .preInsert: "Pre Insert"
        case .postInsert: "Post Insert"
        case .sends: "Bus and Matrix Sends"
        case .main: "Main Sends"
        case .fader: "Fader"
        case .mute: "Mute"
        case .pan: "Pan and Width"
        }
    }
}

enum SurfaceFader: Equatable, Codable {
    case strip(StripID)
    case dca(Int)
    case send(source: StripID, destination: StripID, useDestinationCustomization: Bool)
    case selectedSend(destination: StripID, useDestinationCustomization: Bool)
    case fxParameter(slot: Int, parameter: Int)
    case midi(channel: Int, cc: Int)
    case empty

    fileprivate init(_ fader: SCMobileFader) {
        let strip = StripID(kind: fader.stripKind, index: fader.identifier)
        let destination = StripID(kind: fader.destinationKind, index: fader.destinationID)
        switch fader.kind {
        case .strip:
            self = .strip(strip)
        case .dca:
            self = .dca(fader.identifier)
        case .send:
            self = .send(source: strip, destination: destination,
                         useDestinationCustomization: fader.usesDestinationCustomization)
        case .selectedSend:
            self = .selectedSend(destination: destination,
                                 useDestinationCustomization: fader.usesDestinationCustomization)
        case .fxParameter:
            self = .fxParameter(slot: fader.identifier, parameter: fader.destinationID)
        case .midi:
            self = .midi(channel: fader.identifier, cc: fader.destinationID)
        default:
            self = .empty
        }
    }
}

struct SurfaceLayer: Equatable, Identifiable {
    let id: String
    let title: String
    let slots: [SurfaceFader]
    let isUser: Bool
    let hasFactoryOverride: Bool

    init(id: String, title: String, slots: [SurfaceFader], isUser: Bool = false, hasFactoryOverride: Bool = false) {
        self.id = id
        self.title = title
        self.slots = slots
        self.isUser = isUser
        self.hasFactoryOverride = hasFactoryOverride
    }
}

enum SurfaceSpill: Equatable {
    case dca(Int), bus(Int), fx(Int), sends(StripID), main(Int), matrix(Int)

    var target: (kind: Int, index: Int, source: StripID) {
        let unused = StripID(kind: -1, index: 0)
        switch self {
        case let .dca(index): return (0, index, unused)
        case let .bus(index): return (1, index, unused)
        case let .fx(index): return (2, index, unused)
        case let .sends(id): return (4, 0, id)
        case let .main(index): return (5, index, unused)
        case let .matrix(index): return (6, index, unused)
        }
    }
}

enum MainMeterSource: Hashable, CaseIterable, Identifiable {
    case main(Int), matrix(Int), phones, speakers, selected

    static let allCases = (0..<4).map(Self.main) + (0..<8).map(Self.matrix) + [.phones, .speakers, .selected]

    var id: Self { self }
    var title: String {
        switch self {
        case .main(let index): "Main \(index + 1)"
        case .matrix(let index): "Matrix \(index + 1)"
        case .phones: "Phones"
        case .speakers: "Speakers"
        case .selected: "Selected Channel"
        }
    }

    var supportsTapSelection: Bool { self != .phones && self != .speakers }

    // Retain the desktop preference values, independent of menu order.
    fileprivate var setting: Int {
        switch self {
        case .speakers: 0
        case .main(let index): index + 1
        case .matrix(let index): index + 5
        case .phones: 13
        case .selected: 14
        }
    }
}

enum MainMeterTap: Int, CaseIterable, Identifiable {
    case auto, pre, post
    var id: Self { self }
    var title: String {
        switch self {
        case .auto: "Auto"
        case .pre: "Pre"
        case .post: "Post"
        }
    }
}

struct MixerMeterPair: Equatable, Codable {
    let left: Double
    let right: Double
    static let silence = Self(left: -80, right: -80)
}

struct MixerStrip: Identifiable, Equatable {
    let id: StripID
    // Input channels use their console position. The ID survives show edits.
    let number: Int
    let name: String
    let colorIndex: Int
    let storedColorIndex: Int
    let iconIndex: Int
    let recallSafe: Bool
    let customizationLinked: Bool
    let usesInputColor: Bool
    let fader: Double
    let pan: Double
    let width: Double
    let muted: Bool
    let inheritedMute: Bool
    let solo: Bool
    let levelLeft: Double
    let levelRight: Double
    let preMeter: MixerMeterPair
    let postMeter: MixerMeterPair
    let meterStereo: Bool
    let dynamicsReductionDb: Double
    let gateReductionDb: Double
    let gateDetectorDb: Double
    let dynamicsDetectorDb: Double
    let eqMix: Double
    let dynamicsMix: Double
    let dynamicsGain: Double
    let gateActive: Bool
    let input: Int
    let inputRight: Int
    var mainInput: Int { input }
    let mainInputRight: Int
    let altInput: Int
    let altInputRight: Int
    let activeInput: Int
    let activeInputRight: Int
    let altSelected: Bool
    let usingAltInput: Bool
    let canSelectInput: Bool
    let stereo: Bool
    let trim: Double
    let polarityInverted: Bool
    let balance: Double
    let lowCut: Bool
    let lowCutHz: Double
    let lowCutSlope: Int
    let highCut: Bool
    let highCutHz: Double
    let highCutSlope: Int
    let delayEnabled: Bool
    let delayMs: Double
    let gate: Bool
    let eq: Bool
    let dynamics: Bool
    let processOrder: Int
    let tapPoint: Int
}

struct MixerInputGain {
    let sourceID: Int
    let value: Double
    let range: ClosedRange<Double>
}

enum MixerSendMode: String, CaseIterable, Codable {
    case tap, post, group
}

struct MixerSend {
    let level: Double
    let enabled: Bool
    let preFader: Bool
    let isGroup: Bool
    let pan: Double
    let panLink: SCMobileSendPanLink
    let supportsPan: Bool
    let supportsPanLink: Bool
    let supportsIgnoreMute: Bool
    let ignoreMute: Bool

    var mode: MixerSendMode { isGroup ? .group : (preFader ? .tap : .post) }
}

struct MixerSidechain {
    let source: StripID?
    let sourceUnavailable: Bool
    let tap: Int
    let filter: Int
    let frequency: Double
    let q: Double

    init(_ settings: SCMobileSidechain) {
        source = settings.sourceKind >= 0 ? StripID(kind: settings.sourceKind, index: settings.sourceID) : nil
        sourceUnavailable = settings.sourceKind == -2
        tap = settings.tap
        filter = settings.filter
        frequency = settings.frequency.isFinite ? min(20_000, max(20, Double(settings.frequency))) : 1002.374
        q = settings.q.isFinite ? min(10, max(0.44, Double(settings.q))) : 1.995882
    }
}

enum MixerCrossoverMode: Int, CaseIterable, Identifiable, Codable {
    case flat, low, high, sixDbPerOctave, twelveDbPerOctave, peak

    var id: Self { self }

    var title: String {
        switch self {
        case .flat: "Flat"
        case .low: "Low"
        case .high: "High"
        case .sixDbPerOctave: "6 dB/oct"
        case .twelveDbPerOctave: "12 dB/oct"
        case .peak: "Peak"
        }
    }
}

struct MixerCrossover {
    let mode: MixerCrossoverMode
    let frequency: Double
    let q: Double
    let depth: Double

    init(_ settings: SCMobileCrossover) {
        mode = MixerCrossoverMode(rawValue: settings.mode) ?? .flat
        frequency = settings.frequency.isFinite ? min(20_000, max(20, Double(settings.frequency))) : 1002.374
        q = settings.q.isFinite ? min(4, max(0.4, Double(settings.q))) : 0.4
        depth = settings.depth.isFinite ? min(30, max(-30, Double(settings.depth))) : 6
    }
}

struct MixerParameter: Identifiable {
    let id: Int
    let token: String
    let name: String
    let value: Double
    let min: Double
    let max: Double
    let defaultValue: Double
    let valueText: String
    let position: Double
    let choices: [String]

    init(_ parameter: SCMobileParameter) {
        id = parameter.index
        token = parameter.token
        name = parameter.name
        value = Double(parameter.value)
        min = Double(parameter.minimum)
        max = Double(parameter.maximum)
        defaultValue = Double(parameter.defaultValue)
        valueText = parameter.text
        position = Double(parameter.position)
        choices = parameter.choices
    }
}

struct MixerProcessorModel: Identifiable {
    let id: Int
    let token: String
    let name: String
}

struct MixerFXSlot: Identifiable, Equatable {
    let id: Int
    let name: String
    let model: Int
    let bypassed: Bool
    let mix: Double
    let users: Int
    let levelLeft: Double
    let levelRight: Double
}

enum MixerInsertMode: Int, CaseIterable, Codable {
    case fx, automixX, automixY

    var title: String {
        switch self {
        case .fx: "FX"
        case .automixX: "Auto X"
        case .automixY: "Auto Y"
        }
    }
}

struct MixerInsert {
    let slot: Int
    let enabled: Bool
    let mode: MixerInsertMode
    let weightDb: Double
    let automixAttenuationDb: Double
}

struct GroupID: Hashable, Codable {
    let kind: Int
    let index: Int
}

struct MixerGroup: Identifiable, Equatable {
    let id: GroupID
    let name: String
    let fader: Double
    let muted: Bool
    let solo: Bool
}

struct OutputSource: Hashable, Codable {
    let kind: Int
    let index: Int
    let side: Int
}

enum MixerMonitorPath: Int, CaseIterable, Identifiable, Codable {
    case speakers, phones

    var id: Self { self }
    var title: String { self == .speakers ? "Speakers" : "Phones" }
    static let outputKind = 5
}

enum MixerSoloBus: Int, CaseIterable, Identifiable, Codable {
    case phones, speakers, both

    var id: Self { self }
    var title: String {
        switch self {
        case .phones: "Phones"
        case .speakers: "Speakers"
        case .both: "Phones + Speakers"
        }
    }

    // The engine places LISTEN on the first selected path, with Speakers first.
    var listenPath: MixerMonitorPath { self == .phones ? .phones : .speakers }
}

enum MixerSoloMode: Int, CaseIterable, Identifiable, Codable {
    case live, studio, inPlace

    var id: Self { self }
    var title: String {
        switch self {
        case .live: "Live"
        case .studio: "Studio"
        case .inPlace: "Solo in Place"
        }
    }
}

enum MixerListenMode: Int, Codable {
    case eqBand = 1, gateKey, dynamicsKey, crossover

    var title: String {
        switch self {
        case .eqBand: "EQ Band Solo"
        case .gateKey: "Gate Key Solo"
        case .dynamicsKey: "Dynamics Key Solo"
        case .crossover: "Crossover Solo"
        }
    }
}

struct MixerListen: Equatable {
    let mode: MixerListenMode
    let strip: StripID
    var band: Int? = nil

    func matches(_ mode: MixerListenMode, strip: StripID) -> Bool {
        self.mode == mode && self.strip == strip
    }
}

struct MixerMonitorOutput {
    let left: Int
    let right: Int
    let levelDb: Double
}

enum MixerRtaScope: Int, Hashable {
    case meters, equalizer, filter

    var responseBlock: Int? {
        switch self {
        case .meters: nil
        case .equalizer: 1
        case .filter: 3
        }
    }
}

struct MixerRtaFrame {
    let levels: [Float]
    let peaks: [Float]
}

struct MixerTapEqBand {
    var frequency: Double
    var gain: Double
    var q: Double
}

enum MixerAudioDevice: String, CaseIterable, Identifiable, Codable {
    case usb, builtIn

    var id: Self { self }
    var title: String { self == .usb ? "USB Interface" : "Built-in Mic & Speakers" }

    func inputTitle(_ port: Int) -> String {
        self == .builtIn && port == 1 ? "Built-in Mic" : "USB \(port)"
    }
}

@MainActor
final class MixerModel: ObservableObject {
    @Published private(set) var strips = [MixerStrip]()
    @Published private(set) var fxSlots = [MixerFXSlot]()
    @Published private(set) var groups = [MixerGroup]()
    @Published private(set) var scenes = [String]()
    @Published private(set) var showName = "Small Gig"
    @Published private var surfaceLayerCatalog = [[SurfaceLayer]]()
    @Published private(set) var surfaceSpill: SurfaceLayer?
    @Published private(set) var surfaceSpillTarget: SurfaceSpill?
    let audioRunning = false
    let audioStatus = "Audio is unavailable in the UI preview."
    @Published private(set) var audioDevice = MixerAudioDevice.usb
    @Published private(set) var requestedBufferFrames = 256
    let inputChannels = 0
    let outputChannels = 0
    @Published private(set) var revision = 0
    @Published private(set) var mainMeterSource = MainMeterSource.main(0)
    @Published private(set) var mainMeterTap = MainMeterTap.auto
    @Published private(set) var listening: MixerListen?
    @Published var notice: String?

    private let mixer: SCMobileMixer
    let rtaFrequencies = (0...128).map { 20 * pow(1_000, Double($0) / 128) }
    private var stripNames = [StripID: String]()
    private var fxNames = [Int: String]()
    private var groupNames = [GroupID: String]()
    private var lastFXTempoTap: (slot: Int, model: Int, uptime: Double)?
    let channelProcessingOrders: [[String]]
    let mixerTitle = "Gigxer"
    var routeInputCount: Int {
        audioDevice == .builtIn ? 1 : (inputChannels > 0 ? inputChannels : 8)
    }

    var routeOutputCount: Int {
        audioDevice == .builtIn ? (outputChannels > 0 ? outputChannels : 2) : max(4, outputChannels)
    }

    init() {
        mixer = SCMobileMixer()
        channelProcessingOrders = mixer.processingOrders().map { order in
            order.map { block in
                switch block {
                case "G": "Gate"
                case "E": "EQ"
                case "D": "Dynamics"
                case "I": "Insert 1"
                default: String(block)
                }
            }
        }
        mixer.setShowName("Small Gig")
        refreshShow()
    }

    private func refreshStrips() {
        var snapshot = [MixerStrip]()
        snapshot.reserveCapacity(strips.count)
        for kind in 0...4 {
            for position in 0..<mixer.stripCount(kind: kind) {
                let strip = mixer.strip(kind: kind, index: position)
                let id = StripID(kind: kind, index: strip.id)
                let name: String
                if let cached = stripNames[id] {
                    name = cached
                } else {
                    name = mixer.stripName(kind: kind, id: id.index)
                    stripNames[id] = name
                }
                snapshot.append(MixerStrip(
                    id: id, number: kind == 0 ? position + 1 : id.index + 1,
                    name: name, colorIndex: strip.colorIndex, storedColorIndex: strip.storedColorIndex,
                    iconIndex: strip.iconIndex,
                    recallSafe: strip.recallSafe, customizationLinked: strip.customizationLinked, usesInputColor: strip.usesInputColor,
                    fader: Double(strip.faderDb), pan: Double(strip.pan), width: Double(strip.width),
                    muted: strip.muted, inheritedMute: strip.inheritedMute, solo: strip.solo,
                    levelLeft: -80, levelRight: -80, preMeter: .silence, postMeter: .silence,
                    meterStereo: strip.meterStereo, dynamicsReductionDb: 0, gateReductionDb: 0,
                    gateDetectorDb: -120, dynamicsDetectorDb: -120,
                    eqMix: Double(strip.eqMix), dynamicsMix: Double(strip.dynamicsMix), dynamicsGain: Double(strip.dynamicsGain),
                    gateActive: false,
                    input: strip.inputLeft + 1, inputRight: strip.inputRight + 1,
                    mainInputRight: strip.mainInputRight + 1, altInput: strip.altInputLeft + 1,
                    altInputRight: strip.altInputRight + 1, activeInput: strip.activeInputLeft + 1,
                    activeInputRight: strip.activeInputRight + 1, altSelected: strip.altSelected,
                    usingAltInput: strip.usingAltInput, canSelectInput: strip.canSelectInput,
                    stereo: kind < 2 ? strip.stereo : !strip.mono, trim: Double(strip.trimDb),
                    polarityInverted: strip.polarityInverted, balance: Double(strip.balanceDb),
                    lowCut: strip.lowCut, lowCutHz: Double(strip.lowCutHz), lowCutSlope: strip.lowCutSlope,
                    highCut: strip.highCut, highCutHz: Double(strip.highCutHz), highCutSlope: strip.highCutSlope,
                    delayEnabled: strip.delayEnabled, delayMs: Double(strip.delayMs),
                    gate: strip.gate, eq: strip.eq, dynamics: strip.dynamics,
                    processOrder: strip.processOrder, tapPoint: strip.tapPoint
                ))
            }
        }
        if strips != snapshot { strips = snapshot }
    }

    func setMainMeterSource(_ source: MainMeterSource) {
        guard MainMeterSource.allCases.contains(source) else { return }
        mainMeterSource = source
    }

    func setMainMeterTap(_ tap: MainMeterTap) {
        mainMeterTap = tap
    }

    func mainMeterLevels(selected: StripID?) -> MixerMeterPair {
        let id: StripID?
        switch mainMeterSource {
        case .main(let index): id = StripID(kind: 3, index: index)
        case .matrix(let index): id = StripID(kind: 4, index: index)
        case .phones, .speakers: return .silence
        case .selected: id = selected
        }
        guard let id, let strip = strips.first(where: { $0.id == id }) else { return .silence }
        let isPre = mainMeterTap == .pre || (mainMeterTap == .auto && id.kind < 2)
        let levels = isPre ? strip.preMeter : strip.postMeter
        return strip.meterStereo ? levels : MixerMeterPair(left: levels.left, right: levels.left)
    }

    private func refreshFX() {
        let snapshot = (0..<mixer.fxSlotCount()).map { index in
            let slot = mixer.fxSlot(slot: index)
            let name: String
            if let cached = fxNames[slot.model] {
                name = cached
            } else {
                name = mixer.fxSlotName(slot: index)
                fxNames[slot.model] = name
            }
            return MixerFXSlot(id: index, name: name, model: slot.model, bypassed: slot.bypassed,
                               mix: Double(slot.mix), users: slot.users,
                               levelLeft: -80, levelRight: -80)
        }
        if fxSlots != snapshot { fxSlots = snapshot }
    }

    private func refreshGroups() {
        let snapshot = (0...1).flatMap { kind in
            (0..<mixer.groupCount(kind: kind)).map { index in
                let id = GroupID(kind: kind, index: index)
                let state = mixer.group(kind: kind, index: index)
                let name: String
                if let cached = groupNames[id] {
                    name = cached
                } else {
                    name = mixer.groupName(kind: kind, index: index)
                    groupNames[id] = name
                }
                let solo = state.solo
                return MixerGroup(id: id, name: name, fader: Double(state.faderDb),
                                  muted: state.muted, solo: solo)
            }
        }
        if groups != snapshot { groups = snapshot }
    }

    private func refreshShow() {
        lastFXTempoTap = nil
        stripNames.removeAll()
        groupNames.removeAll()
        showName = mixer.showName()
        scenes = mixer.sceneNames()
        refreshSurfaceLayers()
        refreshStrips()
        refreshFX()
        refreshGroups()
        revision += 1
    }

    private func refreshSurfaceLayers() {
        let layers = (0..<3).map { section in
            mixer.surfaceLayers(section: section).map {
                SurfaceLayer(id: $0.identifier, title: $0.title, slots: $0.slots.map(SurfaceFader.init),
                             isUser: $0.isUser, hasFactoryOverride: $0.hasFactoryOverride)
            }
        }
        if surfaceLayerCatalog != layers { surfaceLayerCatalog = layers }
    }

    func surfaceLayers(section: Int) -> [SurfaceLayer] {
        guard surfaceLayerCatalog.indices.contains(section) else { return [] }
        return surfaceLayerCatalog[section]
    }

    func toggleSurfaceSpill(_ spill: SurfaceSpill) {
        let target = spill.target
        guard mixer.toggleSurfaceSpill(kind: target.kind, index: target.index,
                                       sourceKind: target.source.kind, sourceID: target.source.index) else { return }
        surfaceSpillTarget = surfaceSpillTarget == spill ? nil : spill
        refreshSurfaceSpill()
    }

    func endSurfaceSpill() {
        mixer.endSurfaceSpill()
        surfaceSpill = nil
        surfaceSpillTarget = nil
    }

    private func refreshSurfaceSpill() {
        let layer = mixer.surfaceSpill().map {
            SurfaceLayer(id: $0.identifier, title: $0.title, slots: $0.slots.map(SurfaceFader.init))
        }
        if surfaceSpill != layer { surfaceSpill = layer }
        if layer == nil && surfaceSpillTarget != nil { surfaceSpillTarget = nil }
    }

    var surfaceLayerSlotLimit: Int { mixer.surfaceLayerSlotLimit() }

    func surfaceLayerSelection(section: Int) -> (id: String, offset: Int) {
        (mixer.surfaceLayerSelectedID(section: section), mixer.surfaceLayerOffset(section: section))
    }

    @discardableResult
    func setSurfaceLayerSelection(section: Int, id: String, offset: Int) -> Bool {
        guard mixer.setSurfaceLayerSelection(id, section: section, offset: offset) else { return false }
        changed(refresh: false)
        return true
    }

    @discardableResult
    func setSurfaceLayerSlot(section: Int, layerID: String, slot: Int, fader: SurfaceFader) -> Bool {
        let assignment: (kind: SCMobileFaderKind, source: StripID, destination: StripID, destinationControls: Bool)
        let unassigned = StripID(kind: -1, index: 0)
        switch fader {
        case .strip(let strip): assignment = (.strip, strip, unassigned, false)
        case .dca(let index): assignment = (.dca, StripID(kind: -1, index: index), unassigned, false)
        case let .send(source, destination, controls): assignment = (.send, source, destination, controls)
        case let .selectedSend(destination, controls): assignment = (.selectedSend, unassigned, destination, controls)
        case let .fxParameter(slot, parameter):
            assignment = (.fxParameter, StripID(kind: -1, index: slot), StripID(kind: -1, index: parameter), false)
        case let .midi(channel, cc):
            assignment = (.midi, StripID(kind: -1, index: channel), StripID(kind: -1, index: cc), false)
        case .empty: assignment = (.empty, unassigned, unassigned, false)
        }
        guard mixer.setSurfaceLayerSlot(slot, section: section, layerID: layerID, kind: assignment.kind,
                                        stripKind: assignment.source.kind, id: assignment.source.index,
                                        destinationKind: assignment.destination.kind, destinationID: assignment.destination.index,
                                        destinationControls: assignment.destinationControls) else { return false }
        refreshSurfaceLayers()
        changed(refresh: false)
        return true
    }

    @discardableResult
    func swapSurfaceLayerSlots(section: Int, layerID: String, first: Int, second: Int) -> Bool {
        guard mixer.swapSurfaceLayerSlots(layerID, section: section, first: first, second: second) else { return false }
        refreshSurfaceLayers()
        changed(refresh: false)
        return true
    }

    @discardableResult
    func clearSurfaceLayer(section: Int, layerID: String) -> Bool {
        guard mixer.clearSurfaceLayer(layerID, section: section) else { return false }
        refreshSurfaceLayers()
        changed(refresh: false)
        return true
    }

    @discardableResult
    func renameSurfaceLayer(section: Int, layerID: String, name: String) -> Bool {
        guard mixer.renameSurfaceLayer(layerID, section: section, name: name) else { return false }
        refreshSurfaceLayers()
        changed(refresh: false)
        return true
    }

    @discardableResult
    func restoreSurfaceLayer(section: Int, layerID: String) -> Bool {
        guard mixer.restoreSurfaceLayer(layerID, section: section) else { return false }
        refreshSurfaceLayers()
        changed(refresh: false)
        return true
    }

    private func changed(refresh: Bool = true, invalidateControls: Bool = false) {
        if refresh { refreshStrips() }
        if invalidateControls { revision += 1 }
    }

    func initializeChannels(_ destinations: Set<StripID>, scopes: Set<ChannelTransferScope>) -> Int {
        return transferChannel(nil, to: destinations, scopes: scopes)
    }

    func copyChannel(_ source: StripID, to destinations: Set<StripID>, scopes: Set<ChannelTransferScope>) -> Int {
        return transferChannel(source, to: destinations, scopes: scopes)
    }

    private func transferChannel(_ source: StripID?, to destinations: Set<StripID>,
                                 scopes: Set<ChannelTransferScope>) -> Int {
        let mask = scopes.reduce(UInt32(0)) { $0 | (UInt32(1) << $1.rawValue) }
        let targets = destinations.map { SCMobileTransferTarget(kind: $0.kind, identifier: $0.index) }
        let count = targets.withUnsafeBufferPointer {
            mixer.transferChannel(fromKind: source?.kind ?? -1, id: source?.index ?? 0,
                                  targets: $0.baseAddress, count: $0.count, scope: mask)
        }
        if count > 0 {
            if scopes.contains(.customization) {
                stripNames.removeAll(keepingCapacity: true)
            }
            changed(invalidateControls: true)
        }
        return count
    }

    func setFader(_ id: StripID, _ db: Double) {
        mixer.setFader(Float(db), kind: id.kind, id: id.index)
        changed()
    }

    func setPan(_ id: StripID, _ pan: Double) {
        mixer.setPan(Float(pan), kind: id.kind, id: id.index)
        changed()
    }

    func setWidth(_ id: StripID, _ width: Double) {
        mixer.setWidth(Float(width), kind: id.kind, id: id.index)
        changed()
    }

    func setMute(_ id: StripID, _ muted: Bool) {
        mixer.setMute(muted, kind: id.kind, id: id.index)
        changed()
    }

    func pressMute(_ id: StripID) {
        mixer.pressMute(kind: id.kind, id: id.index)
        changed()
    }

    func setSolo(_ id: StripID, _ solo: Bool) {
        mixer.setSolo(solo, kind: id.kind, id: id.index)
        changed()
    }

    func clearSolo() {
        mixer.clearSolo()
        refreshListening()
        refreshGroups()
        changed()
    }

    var soloMode: MixerSoloMode { MixerSoloMode(rawValue: mixer.soloMode()) ?? .live }

    func setSoloMode(_ mode: MixerSoloMode) {
        if mixer.setSoloMode(mode.rawValue) {
            changed(refresh: false, invalidateControls: true)
        }
    }

    func soloBus(for strip: StripID) -> MixerSoloBus {
        MixerSoloBus(rawValue: mixer.stripSoloBus(kind: strip.kind, id: strip.index)) ?? .phones
    }

    func setSoloBus(_ bus: MixerSoloBus, for strip: StripID) {
        if mixer.setStripSoloBus(bus.rawValue, kind: strip.kind, id: strip.index) {
            changed(refresh: false, invalidateControls: true)
        }
    }

    func isSoloSafe(_ strip: StripID) -> Bool {
        mixer.stripSoloSafe(kind: strip.kind, id: strip.index)
    }

    func setSoloSafe(_ safe: Bool, for strip: StripID) {
        mixer.setStripSoloSafe(safe, kind: strip.kind, id: strip.index)
        changed(refresh: false, invalidateControls: true)
    }

    var soloMonitorBus: MixerSoloBus { MixerSoloBus(rawValue: mixer.soloMonitorBus()) ?? .phones }

    func setSoloMonitorBus(_ bus: MixerSoloBus) {
        if mixer.setSoloMonitorBus(bus.rawValue) {
            refreshListening()
            changed(refresh: false, invalidateControls: true)
        }
    }

    func monitorOutput(_ path: MixerMonitorPath) -> MixerMonitorOutput {
        let output = mixer.monitorPath(path.rawValue)
        return MixerMonitorOutput(left: output.left + 1, right: output.right + 1, levelDb: Double(output.levelDb))
    }

    func availableMonitorOutputs(_ path: MixerMonitorPath, side: Int) -> [Int] {
        guard outputChannels > 0 else { return [] }
        return (1...outputChannels).filter { mixer.canSetMonitorOutput($0 - 1, path: path.rawValue, side: side) }
    }

    func setMonitorOutput(_ port: Int, path: MixerMonitorPath, side: Int) {
        guard port == 0 || (port > 0 && port <= outputChannels),
              mixer.setMonitorOutput(port - 1, path: path.rawValue, side: side) else {
            notice = "Choose a USB output that is available for monitoring."
            return
        }
        refreshListening()
        changed(refresh: false, invalidateControls: true)
    }

    func setMonitorLevel(_ level: Double, path: MixerMonitorPath) {
        mixer.setMonitorLevel(Float(level), path: path.rawValue)
        changed(refresh: false, invalidateControls: true)
    }

    var listenMonitorAvailable: Bool {
        let output = monitorOutput(soloMonitorBus.listenPath)
        return [output.left, output.right].contains { $0 > 0 && $0 <= outputChannels }
    }

    func toggleListen(_ strip: StripID, mode: MixerListenMode, band: Int = 0) {
        if listening?.matches(mode, strip: strip) == true { stopListening(); return }
        guard audioRunning, listenMonitorAvailable else { return }
        if mixer.toggleListen(mode: mode.rawValue, kind: strip.kind, id: strip.index, band: band) {
            refreshListening()
        }
    }

    func selectListenBand(_ band: Int, strip: StripID) {
        if mixer.selectListenBand(band, kind: strip.kind, id: strip.index) {
            refreshListening()
        }
    }

    func stopListening() {
        mixer.stopListening()
        refreshListening()
    }

    private func refreshListening() {
        let state = mixer.listenState()
        let active = MixerListenMode(rawValue: state.mode).map {
            MixerListen(mode: $0, strip: StripID(kind: state.kind, index: state.identifier),
                        band: $0 == .eqBand ? state.band : nil)
        }
        if listening != active { listening = active }
    }

    func setName(_ id: StripID, _ name: String) {
        mixer.setStripName(String(name.prefix(48)), kind: id.kind, id: id.index)
        stripNames[id] = nil
        changed()
    }

    func tags(for id: StripID) -> String {
        mixer.stripTags(kind: id.kind, id: id.index)
    }

    func setTags(_ id: StripID, _ tags: String) {
        mixer.setStripTags(tags, kind: id.kind, id: id.index)
        changed(refresh: false, invalidateControls: true)
    }

    func setColor(_ id: StripID, _ colorIndex: Int) {
        mixer.setStripColor(colorIndex, kind: id.kind, id: id.index)
        changed()
    }


    func setRecallSafe(_ id: StripID, _ enabled: Bool) {
        mixer.setStripRecallSafe(enabled, kind: id.kind, id: id.index)
        changed()
    }

    func setCustomizationLinked(_ id: StripID, _ enabled: Bool) {
        mixer.setStripCustomizationLinked(enabled, kind: id.kind, id: id.index)
        changed()
    }

    func setInput(_ id: StripID, left: Int, right: Int) {
        mixer.setInput(left: left - 1, right: right - 1, kind: id.kind, id: id.index)
        changed()
    }

    func setAltInput(_ id: StripID, left: Int, right: Int) {
        guard left >= 0, right >= 0,
              mixer.setAltInput(left: left - 1, right: right - 1, kind: id.kind, id: id.index) else { return }
        changed()
    }

    @discardableResult
    func setInputSelection(_ id: StripID, usingAlt: Bool) -> Bool {
        guard mixer.setInputSelection(usingAlt: usingAlt, kind: id.kind, id: id.index) else { return false }
        changed()
        return true
    }

    func setStereo(_ id: StripID, _ stereo: Bool) {
        guard let strip = strips.first(where: { $0.id == id }) else { return }
        if id.kind > 1 {
            mixer.setMono(!stereo, kind: id.kind, id: id.index)
            changed()
        } else if strip.input > 0 {
            setInput(id, left: strip.input, right: stereo ? strip.input + 1 : 0)
        }
    }

    func setTrim(_ id: StripID, _ db: Double) {
        mixer.setTrim(Float(db), kind: id.kind, id: id.index)
        changed()
    }

    func inputSourceGain(_ port: Int) -> MixerInputGain? {
        guard port > 0, audioDevice != .builtIn || port == 1, inputChannels == 0 || port <= inputChannels else { return nil }
        let state = mixer.inputSourceGain(port: port - 1)
        guard state.available else { return nil }
        return MixerInputGain(sourceID: state.sourceID, value: Double(state.gainDb),
                              range: Double(state.minimumDb)...Double(state.maximumDb))
    }


    func setInputSourceGain(_ port: Int, _ db: Double) {
        guard inputSourceGain(port) != nil, mixer.setInputSourceGain(Float(db), port: port - 1) else { return }
        changed(refresh: false, invalidateControls: true)
    }

    func setPolarity(_ id: StripID, inverted: Bool) {
        mixer.setPolarityInverted(inverted, kind: id.kind, id: id.index)
        changed()
    }

    func setBalance(_ id: StripID, _ db: Double) {
        mixer.setBalance(Float(db), kind: id.kind, id: id.index)
        changed()
    }

    func setLowCut(_ id: StripID, on: Bool, hz: Double) {
        mixer.setLowCut(on: on, hz: Float(hz), kind: id.kind, id: id.index)
        changed()
    }

    func setLowCutSlope(_ id: StripID, _ slope: Int) {
        mixer.setLowCutSlope(slope, kind: id.kind, id: id.index)
        changed()
    }

    func setHighCut(_ id: StripID, on: Bool, hz: Double) {
        mixer.setHighCut(on: on, hz: Float(hz), kind: id.kind, id: id.index)
        changed()
    }

    func setHighCutSlope(_ id: StripID, _ slope: Int) {
        mixer.setHighCutSlope(slope, kind: id.kind, id: id.index)
        changed()
    }

    func setDelayEnabled(_ id: StripID, _ enabled: Bool) {
        mixer.setDelayEnabled(enabled, kind: id.kind, id: id.index)
        changed()
    }

    func setDelayMilliseconds(_ id: StripID, _ milliseconds: Double) {
        mixer.setDelayMilliseconds(Float(milliseconds), kind: id.kind, id: id.index)
        changed()
    }

    func channelTapNames(processOrder: Int) -> [String] {
        let intermediate: [String]
        if channelProcessingOrders.indices.contains(processOrder) {
            intermediate = channelProcessingOrders[processOrder].prefix(3).map { "After \($0)" }
        } else {
            intermediate = ["Tap 3", "Tap 4", "Tap 5"]
        }
        return ["Input", "After Filter"] + intermediate + ["Pre-fader", "Post-fader", "Post-processing"]
    }

    func setProcessOrder(_ id: StripID, _ order: Int) {
        guard id.kind == 0, mixer.setProcessOrder(order, channelID: id.index) else { return }
        changed()
    }

    func setChannelTapPoint(_ id: StripID, _ tap: Int) {
        guard id.kind == 0, mixer.setTapPoint(tap, channelID: id.index) else { return }
        changed()
    }

    func channelTapWidth(_ id: StripID) -> Double { Double(mixer.tapWidth(channelID: id.index)) }

    func setChannelTapWidth(_ id: StripID, _ width: Double) {
        if id.kind == 0, mixer.setTapWidth(Float(width), channelID: id.index) {
            changed(refresh: false, invalidateControls: true)
        }
    }

    func channelTapEqEnabled(_ id: StripID) -> Bool { mixer.tapEqEnabled(channelID: id.index) }

    func setChannelTapEqEnabled(_ id: StripID, _ enabled: Bool) {
        if id.kind == 0, mixer.setTapEqEnabled(enabled, channelID: id.index) {
            changed(refresh: false, invalidateControls: true)
        }
    }

    func channelTapEqBand(_ id: StripID, band: Int) -> MixerTapEqBand {
        var frequency: Float = 1_000
        var gain: Float = 0
        var quality: Float = 1
        mixer.getTapEqBand(band, channelID: id.index, frequency: &frequency, gain: &gain, quality: &quality)
        return MixerTapEqBand(frequency: Double(frequency), gain: Double(gain), q: Double(quality))
    }

    func setChannelTapEqBand(_ id: StripID, band: Int, frequency: Double? = nil, gain: Double? = nil, q: Double? = nil) {
        let current = channelTapEqBand(id, band: band)
        if id.kind == 0, mixer.setTapEqBand(band, channelID: id.index, frequency: Float(frequency ?? current.frequency),
                                         gain: Float(gain ?? current.gain), quality: Float(q ?? current.q)) {
            changed(refresh: false, invalidateControls: true)
        }
    }

    func send(for source: StripID, to destination: StripID) -> MixerSend? {
        guard source != destination, (2...4).contains(destination.kind),
              !(destination.kind == 2 && source.kind > 2),
              !(destination.kind == 3 && source.kind > 2),
              !(destination.kind == 4 && source.kind > 3) else { return nil }
        let value = mixer.send(kind: source.kind, id: source.index, destinationKind: destination.kind,
                               destinationID: destination.index)
        return MixerSend(level: Double(value.levelDb), enabled: value.enabled, preFader: value.pre, isGroup: value.isGroup,
                         pan: Double(value.pan), panLink: value.panLink, supportsPan: value.supportsPan,
                         supportsPanLink: value.supportsPanLink, supportsIgnoreMute: value.supportsIgnoreMute,
                         ignoreMute: value.ignoreMute)
    }

    private func setSend(_ source: StripID, _ destination: StripID, db: Double? = nil, enabled: Bool? = nil) {
        guard let current = send(for: source, to: destination) else { return }
        // A GROUP send follows the source's fader with no independent level.
        if current.isGroup && db != nil { return }
        mixer.setSend(enabled: enabled ?? current.enabled, levelDb: Float(db ?? current.level),
                      pre: current.preFader, kind: source.kind, id: source.index,
                      destinationKind: destination.kind, destinationID: destination.index)
        changed(refresh: false, invalidateControls: true)
    }

    func setSendLevel(_ source: StripID, _ destination: StripID, _ db: Double) {
        setSend(source, destination, db: db)
    }

    func setSendEnabled(_ source: StripID, _ destination: StripID, _ enabled: Bool) {
        setSend(source, destination, enabled: enabled)
    }

    func setSendPreFader(_ source: StripID, _ destination: StripID, _ preFader: Bool) {
        setSendMode(source, destination, preFader ? .tap : .post)
    }

    func setSendMode(_ source: StripID, _ destination: StripID, _ mode: MixerSendMode) {
        let bridgeMode: SCMobileSendMode
        switch mode {
        case .tap: bridgeMode = .tap
        case .post: bridgeMode = .post
        case .group: bridgeMode = .group
        }
        if mixer.setSendMode(bridgeMode, kind: source.kind, id: source.index,
                             destinationKind: destination.kind, destinationID: destination.index) {
            changed(refresh: false, invalidateControls: true)
        }
    }

    func setSendPan(_ source: StripID, _ destination: StripID, _ pan: Double) {
        if mixer.setSendPan(Float(pan), kind: source.kind, id: source.index,
                            destinationKind: destination.kind, destinationID: destination.index) {
            changed(refresh: false, invalidateControls: true)
        }
    }

    func setSendPanLink(_ source: StripID, _ destination: StripID, _ link: SCMobileSendPanLink) {
        if mixer.setSendPanLink(link, kind: source.kind, id: source.index,
                                destinationKind: destination.kind, destinationID: destination.index) {
            changed(refresh: false, invalidateControls: true)
        }
    }

    func setSendIgnoreMute(_ source: StripID, _ destination: StripID, _ enabled: Bool) {
        if mixer.setSendIgnoreMute(enabled, kind: source.kind, id: source.index,
                                   destinationKind: destination.kind, destinationID: destination.index) {
            changed(refresh: false, invalidateControls: true)
        }
    }

    func setProcessingEnabled(_ id: StripID, block: Int, enabled: Bool) {
        mixer.setProcessingEnabled(enabled, block: block, kind: id.kind, id: id.index)
        changed(invalidateControls: true)
    }

    func setProcessorMix(_ id: StripID, block: Int, value: Double) {
        mixer.setProcessorMix(Float(value), block: block, kind: id.kind, id: id.index)
        changed(invalidateControls: true)
    }

    func setDynamicsGain(_ id: StripID, _ gain: Double) {
        mixer.setDynamicsGain(Float(gain), kind: id.kind, id: id.index)
        changed()
    }

    func dynamicsCurve(_ id: StripID, block: Int, inputs: [Float]) -> [Float] {
        var outputs = [Float](repeating: 0, count: inputs.count)
        return mixer.readDynamicsCurve(block: block, kind: id.kind, id: id.index,
                                       inputs: inputs, outputs: &outputs, count: inputs.count) ? outputs : []
    }

    func sidechain(_ id: StripID, block: Int) -> MixerSidechain {
        MixerSidechain(mixer.sidechain(block: block, kind: id.kind, id: id.index))
    }

    func setSidechainSource(_ id: StripID, block: Int, source: StripID?) {
        if mixer.setSidechainSource(kind: id.kind, id: id.index, block: block,
                                    sourceKind: source?.kind ?? -1, sourceID: source?.index ?? -1) {
            changed(refresh: false, invalidateControls: true)
        }
    }

    func setSidechainTap(_ id: StripID, block: Int, tap: Int) {
        mixer.setSidechainTap(tap, block: block, kind: id.kind, id: id.index)
        changed(refresh: false, invalidateControls: true)
    }

    func setSidechainFilter(_ id: StripID, block: Int, filter: Int? = nil, frequency: Double? = nil, q: Double? = nil) {
        let current = sidechain(id, block: block)
        mixer.setSidechainFilter(filter ?? current.filter, frequency: Float(frequency ?? current.frequency), q: Float(q ?? current.q),
                                 block: block, kind: id.kind, id: id.index)
        changed(refresh: false, invalidateControls: true)
    }

    func crossover(_ id: StripID) -> MixerCrossover {
        MixerCrossover(mixer.crossover(kind: id.kind, id: id.index))
    }

    func setCrossover(_ id: StripID, mode: MixerCrossoverMode? = nil, frequency: Double? = nil, q: Double? = nil, depth: Double? = nil) {
        if mode == .flat, listening == MixerListen(mode: .crossover, strip: id) { stopListening() }
        let current = crossover(id)
        mixer.setCrossover(mode: (mode ?? current.mode).rawValue, frequency: Float(frequency ?? current.frequency),
                           q: Float(q ?? current.q), depth: Float(depth ?? current.depth), kind: id.kind, id: id.index)
        changed(refresh: false, invalidateControls: true)
    }

    func processorParameters(_ id: StripID, block: Int) -> [MixerParameter] {
        mixer.processorParameters(block: block, kind: id.kind, id: id.index).map(MixerParameter.init)
    }

    func setParameterPosition(_ id: StripID, block: Int, parameter: Int, position: Double) {
        mixer.setProcessorPosition(Float(position), parameter: parameter, block: block, kind: id.kind, id: id.index)
        changed(refresh: false, invalidateControls: true)
    }

    func setParameterValues(_ id: StripID, block: Int, values: [(parameter: Int, value: Double)]) {
        for (parameter, value) in values {
            mixer.setProcessorValue(Float(value), parameter: parameter, block: block, kind: id.kind, id: id.index)
        }
        changed(refresh: false, invalidateControls: true)
    }

    func processorModels(_ id: StripID, block: Int) -> [MixerProcessorModel] {
        mixer.models(block: block, kind: id.kind).map {
            MixerProcessorModel(id: $0.index, token: $0.token, name: $0.name)
        }
    }

    func selectedProcessorModel(_ id: StripID, block: Int) -> Int {
        mixer.selectedModel(block: block, kind: id.kind, id: id.index)
    }

    func setProcessorModel(_ id: StripID, block: Int, model: Int) {
        guard model != selectedProcessorModel(id, block: block) else { return }
        if block == 1, listening?.matches(.eqBand, strip: id) == true { stopListening() }
        mixer.setModel(model, block: block, kind: id.kind, id: id.index)
        changed(invalidateControls: true)
    }

    func fxModels(slot: Int) -> [MixerProcessorModel] {
        mixer.fxModels(slot: slot).map { MixerProcessorModel(id: $0.index, token: $0.token, name: $0.name) }
    }

    func fxSlotReservations(for id: StripID, post: Bool) -> [Int] {
        mixer.fxSlotReservations(kind: id.kind, id: id.index, post: post).map(\.intValue)
    }

    @discardableResult
    func addBuiltInEffect(_ effect: Int, to id: StripID, post: Bool) -> Bool {
        guard mixer.insertBuiltInFx(effect, kind: id.kind, id: id.index, post: post) >= 0 else {
            notice = "No compatible empty FX slot is available. Assign an unused rack effect or free a slot in Effects."
            return false
        }
        refreshFX()
        changed(refresh: false, invalidateControls: true)
        return true
    }

    @discardableResult
    func assignRackEffect(_ slot: Int, to id: StripID, post: Bool) -> Bool {
        guard mixer.assignLoadedFx(slot, kind: id.kind, id: id.index, post: post) else {
            notice = "FX \(slot + 1) is unavailable for this insert. Check its effect and assignments in the rack."
            return false
        }
        refreshFX()
        changed(refresh: false, invalidateControls: true)
        return true
    }

    func fxParameters(slot: Int) -> [MixerParameter] {
        mixer.fxParameters(slot: slot).map(MixerParameter.init)
    }

    func setFXModel(slot: Int, model: Int) {
        guard mixer.setFxModel(model, slot: slot) else {
            notice = "This effect is unavailable in slot \(slot + 1)."
            return
        }
        refreshFX()
        changed(refresh: false, invalidateControls: true)
    }

    func setFXBypass(slot: Int, bypassed: Bool) {
        mixer.setFxBypassed(bypassed, slot: slot)
        refreshFX()
        changed(refresh: false)
    }

    func setFXMix(slot: Int, mix: Double) {
        mixer.setFxMix(Float(mix), slot: slot)
        refreshFX()
        changed(refresh: false)
    }

    func setFXParameterPosition(slot: Int, parameter: Int, position: Double) {
        mixer.setFxParameterPosition(Float(position), parameter: parameter, slot: slot)
        changed(refresh: false, invalidateControls: true)
    }

    func fxTapTempoPeriod(slot: Int) -> Double? {
        let period = Double(mixer.fxTapTempoPeriod(slot: slot))
        return period.isFinite && period >= 0 ? period : nil
    }

    func fxTapTempoSlot(for id: StripID, post: Bool) -> Int? {
        let slot = mixer.fxTapTempoSlot(post: post, kind: id.kind, id: id.index)
        return slot >= 0 ? slot : nil
    }

    @discardableResult
    func tapFXTempo(slot: Int) -> Bool {
        guard fxTapTempoPeriod(slot: slot) != nil else { return false }
        let now = ProcessInfo.processInfo.systemUptime
        let model = mixer.fxSlot(slot: slot).model
        let previous = lastFXTempoTap
        lastFXTempoTap = (slot, model, now)
        guard let previous, previous.slot == slot, previous.model == model,
              mixer.setFxTapTempoInterval(Float((now - previous.uptime) * 1000), slot: slot) else { return false }
        changed(refresh: false, invalidateControls: true)
        return true
    }

    func resetFXParameters(slot: Int) {
        mixer.resetFxParameters(slot: slot)
        changed(refresh: false, invalidateControls: true)
    }

    func resetFXParameter(slot: Int, parameter: Int) {
        mixer.resetFxParameter(parameter, slot: slot)
        changed(refresh: false, invalidateControls: true)
    }

    func applyInsertCustomization(_ id: StripID, post: Bool) {
        if mixer.applyInsertCustomization(post: post, kind: id.kind, id: id.index) {
            stripNames[id] = nil
            changed()
        }
    }

    func insert(for id: StripID, post: Bool) -> MixerInsert? {
        guard id.kind != 1 || !post else { return nil }
        let insert = mixer.insert(post: post, kind: id.kind, id: id.index)
        let attenuation = Double(insert.automixAttenuationDb)
        return MixerInsert(slot: insert.slot, enabled: insert.enabled, mode: MixerInsertMode(rawValue: insert.mode) ?? .fx,
                           weightDb: Double(insert.weightDb), automixAttenuationDb: attenuation)
    }

    func setInsert(_ id: StripID, post: Bool, slot: Int, enabled: Bool) {
        if enabled {
            assignRackEffect(slot, to: id, post: post)
            return
        }
        mixer.setInsert(slot: slot, enabled: enabled, post: post, kind: id.kind, id: id.index)
        refreshFX()
        changed(refresh: false, invalidateControls: true)
    }

    func setPostInsertMode(_ id: StripID, _ mode: MixerInsertMode) {
        guard mixer.setPostInsertMode(mode.rawValue, kind: id.kind, id: id.index) else { return }
        refreshFX()
        changed(refresh: false, invalidateControls: true)
    }

    func setPostInsertEnabled(_ id: StripID, _ enabled: Bool) {
        guard mixer.setPostInsertEnabled(enabled, kind: id.kind, id: id.index) else { return }
        refreshFX()
        changed(refresh: false, invalidateControls: true)
    }

    func setAutomixWeight(_ id: StripID, _ db: Double) {
        guard mixer.setAutomixWeight(Float(db), kind: id.kind, id: id.index) else { return }
        changed(refresh: false, invalidateControls: true)
    }

    func automixEnabled(group: Int) -> Bool {
        mixer.automixEnabled(group: group)
    }

    func setAutomixEnabled(group: Int, _ enabled: Bool) {
        guard (0..<2).contains(group) else { return }
        mixer.setAutomixEnabled(enabled, group: group)
        changed(refresh: false, invalidateControls: true)
    }

    func setGroupFader(_ id: GroupID, _ value: Double) {
        mixer.setGroupFader(Float(value), kind: id.kind, index: id.index)
        refreshGroups()
        changed(refresh: false)
    }

    func setGroupMute(_ id: GroupID, _ muted: Bool) {
        mixer.setGroupMute(muted, kind: id.kind, index: id.index)
        refreshGroups()
        changed(refresh: false)
    }

    func setGroupSolo(_ id: GroupID, _ solo: Bool) {
        mixer.setGroupSolo(solo, kind: id.kind, index: id.index)
        refreshGroups()
        changed(refresh: false)
    }

    func setGroupName(_ id: GroupID, _ name: String) {
        mixer.setGroupName(String(name.prefix(48)), kind: id.kind, index: id.index)
        groupNames[id] = nil
        refreshGroups()
        changed(refresh: false)
    }

    func isMember(_ strip: StripID, of group: GroupID) -> Bool {
        mixer.isGroupMember(kind: strip.kind, id: strip.index, groupKind: group.kind, groupIndex: group.index)
    }

    func setMembership(_ strip: StripID, group: GroupID, enabled: Bool) {
        mixer.setGroupMembership(enabled, kind: strip.kind, id: strip.index,
                                 groupKind: group.kind, groupIndex: group.index)
        changed(refresh: false, invalidateControls: true)
    }

    func outputSource(port: Int) -> OutputSource {
        let source = mixer.outputSource(port: port - 1)
        return OutputSource(kind: source.kind, index: source.index, side: source.side)
    }

    func setOutput(port: Int, source: OutputSource) {
        if outputSource(port: port).kind == MixerMonitorPath.outputKind { stopListening() }
        if mixer.setOutput(port: port - 1, kind: source.kind, index: source.index, side: source.side) {
            changed(refresh: false, invalidateControls: true)
        } else {
            notice = "That source could not be patched to USB output \(port)."
        }
    }

    func sceneInfo(_ index: Int) -> MixerScene? {
        guard let info = mixer.sceneInfo(index: index) else { return nil }
        return MixerScene(id: index, name: info.name, kind: MixerSceneKind(rawValue: info.kind) ?? .unknown,
                          notes: info.notes, fadeSeconds: info.fadeSeconds, tag: info.tag, skip: info.skip,
                          link: info.link, snippetCount: info.snippetCount, origin: info.origin, target: info.target)
    }

    func sceneScope(_ index: Int) -> SceneScope? {
        mixer.sceneScope(index: index).map(SceneScope.init)
    }

    func partialSceneScope() -> SceneScope {
        SceneScope(mixer.partialSceneScope())
    }

    func setSceneScope(_ scope: SceneScope, for index: Int) {
        guard mixer.setSceneScope(scope.bridgeValue, index: index) else { return }
        changed(refresh: false, invalidateControls: true)
    }

    func addScene(_ name: String, scope: SceneScope? = nil) {
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty else { return }
        guard mixer.addScene(String(cleanName.prefix(64)), scope: scope?.bridgeValue) >= 0 else { return }
        scenes = mixer.sceneNames()
        changed(refresh: false)
    }

    func recallScene(_ index: Int, scope: SceneScope? = nil, ignoreGlobalSafes: Bool = false) {
        guard let scene = sceneInfo(index), scope == nil || scene.kind.supportsScope else {
            notice = "That scene is unavailable for this recall."
            return
        }
        stopListening()
        let warning: String?
        if let scope {
            warning = mixer.recallScene(index: index, scope: scope.bridgeValue, ignoreGlobalSafes: ignoreGlobalSafes)
        } else {
            warning = mixer.recallScene(index: index)
        }
        if let warning, !warning.isEmpty { notice = warning }
        refreshShow()
        changed(refresh: false)
    }

    func restoreScene(_ index: Int) {
        guard sceneInfo(index)?.kind.supportsScope == true else { return }
        stopListening()
        if let warning = mixer.restoreScene(index: index), !warning.isEmpty { notice = warning }
        refreshShow()
        changed(refresh: false)
    }

    func updateScene(_ index: Int, scope: SceneScope? = nil) {
        guard mixer.updateScene(index: index, scope: scope?.bridgeValue) else { return }
        changed(refresh: false, invalidateControls: true)
    }

    func deleteScene(_ index: Int) {
        mixer.deleteScene(index: index)
        scenes = mixer.sceneNames()
        changed(refresh: false)
    }


    func frequencyResponse(_ source: StripID, scope: MixerRtaScope) -> [Double] {
        guard let block = scope.responseBlock else { return [] }
        return frequencyResponse(source, block: block)
    }

    func crossoverResponse(_ source: StripID) -> [Double] {
        frequencyResponse(source, block: 7)
    }

    func tapEqResponse(_ source: StripID) -> [Double] {
        frequencyResponse(source, block: 4)
    }

    private func frequencyResponse(_ source: StripID, block: Int) -> [Double] {
        let rate = 48_000.0
        let frequencies = Array(rtaFrequencies.prefix { $0 < rate / 2 })
        var response = [Double](repeating: 0, count: frequencies.count)
        return mixer.readResponse(kind: source.kind, id: source.index, block: block,
                                  frequencies: frequencies, response: &response, count: response.count, sampleRate: rate)
            ? response : []
    }

    func setAudioDevice(_ device: MixerAudioDevice) {
        audioDevice = device
    }

    func muteOutputs() {
        mixer.muteOutputStrips()
        changed()
    }

    func setRequestedBufferFrames(_ frames: Int) {
        guard [64, 128, 256, 512].contains(frames) else { return }
        requestedBufferFrames = frames
    }
}

@main
@MainActor
struct SidecarApp: App {
    @StateObject private var model = MixerModel()

    var body: some Scene {
        WindowGroup {
            MixerView(model: model)
                .preferredColorScheme(.dark)
        }
    }
}

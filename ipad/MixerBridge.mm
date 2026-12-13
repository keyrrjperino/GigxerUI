#import "MixerBridge.h"

#include <algorithm>
#include <array>
#include <cmath>
#include <map>
#include <vector>

@interface SCMobileParameter ()
@property(nonatomic, readwrite) NSInteger index, kind, steps;
@property(nonatomic, readwrite) float value, minimum, maximum, defaultValue, position;
@property(nonatomic, copy, readwrite) NSString *token, *name, *unit, *text;
@property(nonatomic, copy, readwrite) NSArray<NSString *> *choices;
@end
@implementation SCMobileParameter
@end

@interface SCMobileModel ()
@property(nonatomic, readwrite) NSInteger index;
@property(nonatomic, copy, readwrite) NSString *token, *name;
@end
@implementation SCMobileModel
@end

@implementation SCMobileSceneStrip
- (instancetype)initWithKind:(NSInteger)kind identifier:(NSInteger)identifier
{
    if ((self = [super init])) {
        _kind = kind;
        _identifier = identifier;
    }
    return self;
}
@end

@implementation SCMobileSceneScope
- (instancetype)init
{
    if ((self = [super init]))
        _strips = @[];
    return self;
}
@end

@interface SCMobileSceneInfo ()
@property(nonatomic, readwrite) NSInteger kind, tag, snippetCount;
@property(nonatomic, readwrite) BOOL skip, link;
@property(nonatomic, readwrite) double fadeSeconds;
@property(nonatomic, copy, readwrite) NSString *name, *notes, *origin, *target;
@property(nonatomic, strong) SCMobileSceneScope *scope;
@end
@implementation SCMobileSceneInfo
@end

@interface SCMobileFader ()
@property(nonatomic, readwrite) SCMobileFaderKind kind;
@property(nonatomic, readwrite) NSInteger stripKind, identifier, destinationKind, destinationID;
@property(nonatomic, readwrite) BOOL usesDestinationCustomization;
@end
@implementation SCMobileFader
@end

@interface SCMobileLayer ()
@property(nonatomic, copy, readwrite) NSString *identifier, *title;
@property(nonatomic, copy, readwrite) NSArray<SCMobileFader *> *slots;
@property(nonatomic, readwrite) BOOL isUser, hasFactoryOverride;
@end
@implementation SCMobileLayer
@end

namespace {
constexpr NSInteger channelKind = 0;
constexpr NSInteger auxKind = 1;
constexpr NSInteger busKind = 2;
constexpr NSInteger mainKind = 3;
constexpr NSInteger matrixKind = 4;
constexpr NSInteger fxCount = 16;
constexpr NSInteger portCount = 24;
constexpr NSInteger slotLimit = 64;
constexpr float minimumFader = -90;
constexpr std::array<NSInteger, 5> stripCounts { 40, 8, 16, 4, 8 };
constexpr std::array<NSInteger, 2> groupCounts { 16, 8 };
constexpr std::array<float, 8> eqFrequencies { 80, 160, 315, 630, 1250, 2500, 5000, 10000 };

bool containsIndex(NSInteger index, size_t size)
{
    return index >= 0 && static_cast<size_t>(index) < size;
}

struct StripState {
    SCMobileStrip values {};
    NSString *name = @"";
    NSString *tags = @"";
    bool soloSafe = false;
    NSInteger soloBus = 0;
    bool followsGlobalInput = false;
    std::array<SCMobileSidechain, 3> sidechains {{ { 0, 0, 0, 0, 1000, 1 }, { 0, 0, 0, 0, 1000, 1 }, { 0, 0, 0, 0, 1000, 1 } }};
    SCMobileCrossover crossover { 0, 1000, 1, 0 };
    std::array<NSInteger, 4> models {};
    std::array<std::map<NSInteger, float>, 4> parameters;
    std::map<std::pair<NSInteger, NSInteger>, SCMobileSend> sends;
    std::array<std::array<bool, 16>, 2> groupMembership {};
    std::array<SCMobileInsert, 2> inserts {{ { -1, 0, false, 0, 0 }, { -1, 0, false, 0, 0 } }};
    float tapWidth = 100;
    bool tapEq = false;
    std::array<std::array<float, 3>, 4> tapBands {{ { 160, 0, 1 }, { 630, 0, 1 }, { 2500, 0, 1 }, { 8000, 0, 1 } }};
};

SCMobileLayer *layer(NSString *identifier, NSString *title, NSArray<SCMobileFader *> *slots)
{
    auto *value = [SCMobileLayer new];
    value.identifier = identifier;
    value.title = title;
    value.slots = slots;
    return value;
}

NSArray<SCMobileFader *> *faders(SCMobileFaderKind kind, NSInteger stripKind, NSInteger first, NSInteger count)
{
    auto *slots = [NSMutableArray<SCMobileFader *> arrayWithCapacity:count];
    for (NSInteger index = first; index < first + count; ++index) {
        auto *fader = [SCMobileFader new];
        fader.kind = kind;
        fader.stripKind = stripKind;
        fader.identifier = index;
        [slots addObject:fader];
    }
    return slots;
}

NSArray<SCMobileLayer *> *factoryLayers(NSInteger section)
{
    auto *buses = layer(@"bus-1", @"BUS 1-16", faders(SCMobileFaderKindStrip, busKind, 0, 16));
    auto *aux = layer(@"aux", @"AUX 1-8", faders(SCMobileFaderKindStrip, auxKind, 0, 8));
    auto *dca = layer(@"dca-1", @"DCA 1-16", faders(SCMobileFaderKindDca, 0, 0, 16));
    auto *mains = faders(SCMobileFaderKindStrip, mainKind, 0, 4);
    auto *matrices = faders(SCMobileFaderKindStrip, matrixKind, 0, 8);
    auto *outputs = layer(@"out-1", @"MAIN 1-4 · MTX 1-8", [mains arrayByAddingObjectsFromArray:matrices]);
    auto *layers = [NSMutableArray<SCMobileLayer *> array];
    if (section == 0) {
        for (NSInteger index = 0; index < 3; ++index) {
            NSString *identifier = [NSString stringWithFormat:@"in-%ld", (long)index + 1];
            NSString *title = [NSString stringWithFormat:@"CH %ld-%ld", (long)index * 12 + 1, (long)(index + 1) * 12];
            [layers addObject:layer(identifier, title, faders(SCMobileFaderKindStrip, channelKind, index * 12, 12))];
        }
        auto *lastChannels = faders(SCMobileFaderKindStrip, channelKind, 36, 4);
        [layers addObject:layer(@"in-4", @"CH 37-40 · AUX 1-8", [lastChannels arrayByAddingObjectsFromArray:aux.slots])];
        [layers addObjectsFromArray:@[buses, outputs, dca]];
    } else {
        auto *inputs = layer(@"inputs", @"CH 1-40", faders(SCMobileFaderKindStrip, channelKind, 0, 40));
        [layers addObjectsFromArray:@[outputs, dca, inputs, aux, buses]];
    }
    for (NSInteger index = 1; index <= 2; ++index) {
        auto *identifier = [NSString stringWithFormat:@"user-%ld", (long)index];
        auto *item = layer(identifier, [NSString stringWithFormat:@"USER %ld", (long)index], @[]);
        item.isUser = YES;
        [layers addObject:item];
    }
    return layers;
}

SCMobileModel *sampleModel(NSInteger index, NSString *token, NSString *name)
{
    auto *model = [SCMobileModel new];
    model.index = index;
    model.token = token;
    model.name = name;
    return model;
}

void addParameter(NSMutableArray<SCMobileParameter *> *list, const std::map<NSInteger, float> &values,
                  NSString *token, NSString *name, NSString *unit, float minimum, float maximum, float initial)
{
    auto *parameter = [SCMobileParameter new];
    parameter.index = list.count;
    parameter.token = token;
    parameter.name = name;
    parameter.unit = unit;
    parameter.minimum = minimum;
    parameter.maximum = maximum;
    parameter.defaultValue = initial;
    auto value = values.find(parameter.index);
    parameter.value = value == values.end() ? initial : value->second;
    parameter.position = (parameter.value - minimum) / (maximum - minimum);
    parameter.text = [NSString stringWithFormat:@"%.1f", parameter.value];
    parameter.choices = @[];
    [list addObject:parameter];
}

NSArray<SCMobileModel *> *sampleFxModels()
{
    return @[sampleModel(0, @"OFF", @"None"), sampleModel(1, @"ROOM", @"Room Reverb"),
             sampleModel(2, @"DELAY", @"Stereo Delay"), sampleModel(3, @"CHORUS", @"Chorus")];
}

SCMobileSend defaultSend(NSInteger destination, NSInteger index)
{
    const bool house = destination == mainKind && index == 0;
    return { .enabled = house, .pre = !house, .levelDb = house ? 0 : minimumFader,
             .supportsPan = true, .supportsPanLink = true, .supportsIgnoreMute = true };
}
}

@implementation SCMobileMixer {
    std::array<std::vector<StripState>, stripCounts.size()> _strips;
    std::array<std::vector<SCMobileGroup>, groupCounts.size()> _groups;
    NSMutableArray<NSString *> *_groupNames[groupCounts.size()];
    std::array<SCMobileOutput, portCount> _outputs;
    std::array<SCMobileMonitorPath, 2> _monitorPaths;
    std::array<SCMobileFx, fxCount> _fx;
    std::array<std::map<NSInteger, float>, fxCount> _fxValues;
    std::array<float, fxCount> _fxTempo;
    std::array<float, portCount> _gain;
    std::array<NSInteger, portCount> _inputColors;
    NSMutableDictionary<NSNumber *, NSString *> *_inputNames;
    NSArray<SCMobileLayer *> *_layers[3];
    NSString *_layerSelection[3];
    std::array<NSInteger, 3> _layerOffsets;
    NSString *_previewTitle;
    NSMutableArray<SCMobileSceneInfo *> *_scenes;
    SCMobileConsoleSetup _console;
    NSInteger _soloMode, _soloMonitor;
    bool _automix[2];
}

- (instancetype)init
{
    if (!(self = [super init]))
        return nil;

    NSArray<NSString *> *prefixes = @[@"CH", @"AUX", @"BUS", @"MAIN", @"MATRIX"];
    NSArray<NSString *> *sampleNames = @[@"Kick", @"Snare", @"Bass", @"Guitar", @"Keys", @"Lead Vocal", @"Backing Vocal", @"Playback"];
    for (NSInteger kind = 0; kind < static_cast<NSInteger>(stripCounts.size()); ++kind) {
        _strips[kind].resize(stripCounts[kind]);
        for (NSInteger index = 0; index < stripCounts[kind]; ++index) {
            auto &strip = _strips[kind][index];
            strip.name = [NSString stringWithFormat:@"%@ %ld", prefixes[kind], (long)index + 1];
            if (kind == channelKind && containsIndex(index, sampleNames.count))
                strip.name = sampleNames[index];
            strip.values.id = index;
            strip.values.faderDb = kind >= busKind ? -12 : -6;
            strip.values.inputLeft = kind == channelKind && index < 8 ? index : -1;
            strip.values.activeInputLeft = strip.values.inputLeft;
            strip.values.inputRight = -1;
            strip.values.mainInputRight = -1;
            strip.values.activeInputRight = -1;
            strip.values.altInputLeft = -1;
            strip.values.altInputRight = -1;
            strip.values.canSelectInput = kind <= auxKind;
            strip.values.lowCutHz = 80;
            strip.values.highCutHz = 12000;
            strip.values.lowCutSlope = 1;
            strip.values.highCutSlope = 1;
            strip.values.width = 100;
            strip.values.eqMix = 1;
            strip.values.dynamicsMix = 1;
            strip.values.stereo = kind >= busKind;
            strip.values.meterStereo = strip.values.stereo;
        }
    }
    _strips[mainKind][0].name = @"HOUSE";
    _strips[mainKind][1].name = @"STAGE MONITOR";
    for (NSInteger kind = 0; kind < static_cast<NSInteger>(groupCounts.size()); ++kind) {
        _groups[kind].resize(groupCounts[kind]);
        _groupNames[kind] = [NSMutableArray arrayWithCapacity:groupCounts[kind]];
        for (NSInteger index = 0; index < groupCounts[kind]; ++index)
            [_groupNames[kind] addObject:[NSString stringWithFormat:@"%@ %ld", kind == 0 ? @"DCA" : @"Mute Group", (long)index + 1]];
    }
    _outputs.fill({ -1, 0, 0 });
    for (NSInteger port = 0; port < 4; ++port)
        _outputs[port] = { mainKind, port / 2, port % 2 };
    _monitorPaths.fill({ -1, -1, -12 });
    for (auto &fx : _fx)
        fx.mix = 1;
    _inputNames = [NSMutableDictionary dictionary];
    _scenes = [NSMutableArray array];
    for (NSInteger section = 0; section < 3; ++section) {
        _layers[section] = factoryLayers(section);
        _layerSelection[section] = _layers[section].firstObject.identifier;
    }
    _previewTitle = @"Small Gig";
    _console.outputProtection = true;
    _console.inputSelectOverride = true;
    return self;
}

- (StripState *)stripStateForKind:(NSInteger)kind id:(NSInteger)identifier
{
    if (!containsIndex(kind, _strips.size()) || !containsIndex(identifier, _strips[kind].size()))
        return nullptr;
    return &_strips[kind][identifier];
}

- (SCMobileGroup *)groupStateForKind:(NSInteger)kind index:(NSInteger)index
{
    if (!containsIndex(kind, _groups.size()) || !containsIndex(index, _groups[kind].size()))
        return nullptr;
    return &_groups[kind][index];
}

- (SCMobileLayer *)layerForSection:(NSInteger)section identifier:(NSString *)identifier
{
    if (containsIndex(section, 3))
        for (SCMobileLayer *item in _layers[section])
            if ([item.identifier isEqualToString:identifier])
                return item;
    return nil;
}

- (SCMobileSend &)sendStateForKind:(NSInteger)kind id:(NSInteger)identifier destinationKind:(NSInteger)destinationKind
                    destinationID:(NSInteger)destinationID
{
    auto &sends = [self stripStateForKind:kind id:identifier]->sends;
    return sends.try_emplace({ destinationKind, destinationID }, defaultSend(destinationKind, destinationID)).first->second;
}

- (NSInteger)stripCountForKind:(NSInteger)kind
{
    return containsIndex(kind, stripCounts.size()) ? stripCounts[kind] : 0;
}

- (SCMobileStrip)stripForKind:(NSInteger)kind index:(NSInteger)index
{
    auto *state = [self stripStateForKind:kind id:index];
    return state ? state->values : SCMobileStrip {};
}

- (NSString *)stripNameForKind:(NSInteger)kind id:(NSInteger)identifier
{
    auto *state = [self stripStateForKind:kind id:identifier];
    return state ? state->name : @"";
}

- (void)setStripName:(NSString *)value kind:(NSInteger)kind id:(NSInteger)identifier
{
    auto *state = [self stripStateForKind:kind id:identifier];
    if (!state)
        return;
    state->name = [value copy];
}

- (NSString *)stripTagsForKind:(NSInteger)kind id:(NSInteger)identifier
{
    auto *state = [self stripStateForKind:kind id:identifier];
    return state ? state->tags : @"";
}

- (void)setStripTags:(NSString *)value kind:(NSInteger)kind id:(NSInteger)identifier
{
    auto *state = [self stripStateForKind:kind id:identifier];
    if (!state)
        return;
    state->tags = [value copy];
}

- (void)setStripColor:(NSInteger)value kind:(NSInteger)kind id:(NSInteger)identifier
{
    auto *state = [self stripStateForKind:kind id:identifier];
    if (!state)
        return;
    state->values.colorIndex = value;
    state->values.storedColorIndex = value;
}

- (BOOL)setStripIcon:(NSInteger)value kind:(NSInteger)kind id:(NSInteger)identifier
{
    auto *state = [self stripStateForKind:kind id:identifier];
    if (!state)
        return NO;
    state->values.iconIndex = value;
    return YES;
}

- (void)setStripRecallSafe:(BOOL)enabled kind:(NSInteger)kind id:(NSInteger)identifier
{
    auto *state = [self stripStateForKind:kind id:identifier];
    if (!state)
        return;
    state->values.recallSafe = enabled;
}

- (void)setStripCustomizationLinked:(BOOL)enabled kind:(NSInteger)kind id:(NSInteger)identifier

{
    auto *state = [self stripStateForKind:kind id:identifier];
    if (!state)
        return;
    state->values.customizationLinked = enabled;
}

- (void)setFader:(float)value kind:(NSInteger)kind id:(NSInteger)identifier
{
    auto *state = [self stripStateForKind:kind id:identifier];
    if (!state)
        return;
    state->values.faderDb = std::clamp(value, minimumFader, 10.0f);
}

- (void)setMute:(BOOL)value kind:(NSInteger)kind id:(NSInteger)identifier
{
    auto *state = [self stripStateForKind:kind id:identifier];
    if (!state)
        return;
    state->values.muted = value;
}

- (void)pressMuteForKind:(NSInteger)kind id:(NSInteger)identifier
{
    auto *state = [self stripStateForKind:kind id:identifier];
    if (!state)
        return;
    state->values.muted = !state->values.muted;
}

- (void)setSolo:(BOOL)value kind:(NSInteger)kind id:(NSInteger)identifier
{
    auto *state = [self stripStateForKind:kind id:identifier];
    if (!state)
        return;
    state->values.solo = value;
}

- (void)clearSolo
{
    for (auto &family : _strips)
        for (auto &strip : family)
            strip.values.solo = false;
    for (auto &family : _groups)
        for (auto &group : family)
            group.solo = false;
}

- (SCMobileListenState)listenState
{
    return { 0, -1, -1, -1 };
}

- (BOOL)toggleListenMode:(NSInteger)mode kind:(NSInteger)kind id:(NSInteger)identifier

{
    return NO;
}

- (BOOL)toggleListenMode:(NSInteger)mode kind:(NSInteger)kind id:(NSInteger)identifier band:(NSInteger)band

{
    return NO;
}

- (BOOL)selectListenBand:(NSInteger)band kind:(NSInteger)kind id:(NSInteger)identifier

{
    return NO;
}

- (void)stopListening
{
}

- (NSInteger)soloMonitorBus
{
    return _soloMonitor;
}

- (NSInteger)soloMode
{
    return _soloMode;
}

- (BOOL)setSoloMode:(NSInteger)mode
{
    _soloMode = mode;
    return YES;
}

- (NSInteger)stripSoloBusForKind:(NSInteger)kind id:(NSInteger)identifier
{
    auto *state = [self stripStateForKind:kind id:identifier];
    return state ? state->soloBus : 0;
}

- (BOOL)setStripSoloBus:(NSInteger)bus kind:(NSInteger)kind id:(NSInteger)identifier
{
    auto *state = [self stripStateForKind:kind id:identifier];
    if (!state)
        return NO;
    state->soloBus = bus;
    return YES;
}

- (BOOL)stripSoloSafeForKind:(NSInteger)kind id:(NSInteger)identifier
{
    auto *state = [self stripStateForKind:kind id:identifier];
    return state && state->soloSafe;
}

- (void)setStripSoloSafe:(BOOL)enabled kind:(NSInteger)kind id:(NSInteger)identifier
{
    auto *state = [self stripStateForKind:kind id:identifier];
    if (!state)
        return;
    state->soloSafe = enabled;
}

- (BOOL)setSoloMonitorBus:(NSInteger)bus
{
    _soloMonitor = bus;
    return YES;
}

- (SCMobileMonitorPath)monitorPathAtIndex:(NSInteger)path
{
    return containsIndex(path, _monitorPaths.size()) ? _monitorPaths[path] : SCMobileMonitorPath { -1, -1, -12 };
}

- (BOOL)canSetMonitorOutput:(NSInteger)port path:(NSInteger)path side:(NSInteger)side

{
    return (port == -1 || containsIndex(port, _outputs.size())) && containsIndex(path, _monitorPaths.size()) && (side == 0 || side == 1);
}

- (BOOL)setMonitorOutput:(NSInteger)port path:(NSInteger)path side:(NSInteger)side

{
    if (![self canSetMonitorOutput:port path:path side:side])
        return NO;
    auto &monitor = _monitorPaths[path];
    if (side == 0)
        monitor.left = port;
    else
        monitor.right = port;
    return YES;
}

- (void)setMonitorLevel:(float)levelDb path:(NSInteger)path
{
    if (containsIndex(path, _monitorPaths.size()))
        _monitorPaths[path].levelDb = levelDb;
}

- (void)setPan:(float)value kind:(NSInteger)kind id:(NSInteger)identifier
{
    auto *state = [self stripStateForKind:kind id:identifier];
    if (!state)
        return;
    state->values.pan = value;
}

- (void)setWidth:(float)value kind:(NSInteger)kind id:(NSInteger)identifier
{
    auto *state = [self stripStateForKind:kind id:identifier];
    if (!state)
        return;
    state->values.width = value;
}

- (SCMobileInputGain)inputSourceGainForPort:(NSInteger)port
{
    if (!containsIndex(port, _gain.size()))
        return { -1, 0, -18, 18, 0.5f, false };
    return { port, _gain[port], -18, 18, 0.5f, true };
}

- (NSString *)inputSourceNameForPort:(NSInteger)port
{
    return _inputNames[@(port)] ?: @"";
}

- (NSInteger)inputSourceColorForPort:(NSInteger)port
{
    return containsIndex(port, _inputColors.size()) ? _inputColors[port] : 0;
}

- (void)setInputSourceName:(NSString *)name port:(NSInteger)port
{
    if (containsIndex(port, _gain.size()))
        _inputNames[@(port)] = [name copy];
}

- (void)setInputSourceColor:(NSInteger)color port:(NSInteger)port
{
    if (containsIndex(port, _inputColors.size()))
        _inputColors[port] = color;
}

- (BOOL)copyInputCustomizationAtPort:(NSInteger)port kind:(NSInteger)kind id:(NSInteger)identifier toStrip:(BOOL)toStrip

{
    auto *state = [self stripStateForKind:kind id:identifier];
    if (!state || !containsIndex(port, _gain.size()))
        return NO;
    if (toStrip) {
        NSString *name = [self inputSourceNameForPort:port];
        if (name.length > 0)
            state->name = name;
        [self setStripColor:_inputColors[port] kind:kind id:identifier];
    } else {
        _inputNames[@(port)] = state->name;
        _inputColors[port] = state->values.colorIndex;
    }
    return YES;
}

- (BOOL)setInputSourceGain:(float)value port:(NSInteger)port
{
    if (!containsIndex(port, _gain.size()))
        return NO;
    _gain[port] = value;
    return YES;
}

- (void)setTrim:(float)value kind:(NSInteger)kind id:(NSInteger)identifier
{
    auto *state = [self stripStateForKind:kind id:identifier];
    if (!state)
        return;
    state->values.trimDb = value;
}

- (void)setPolarityInverted:(BOOL)value kind:(NSInteger)kind id:(NSInteger)identifier

{
    auto *state = [self stripStateForKind:kind id:identifier];
    if (!state)
        return;
    state->values.polarityInverted = value;
}

- (void)setBalance:(float)value kind:(NSInteger)kind id:(NSInteger)identifier
{
    auto *state = [self stripStateForKind:kind id:identifier];
    if (!state)
        return;
    state->values.balanceDb = value;
}

- (void)setMono:(BOOL)value kind:(NSInteger)kind id:(NSInteger)identifier
{
    auto *state = [self stripStateForKind:kind id:identifier];
    if (!state)
        return;
    state->values.mono = value;
}

- (void)setInputLeft:(NSInteger)left right:(NSInteger)right kind:(NSInteger)kind id:(NSInteger)identifier

{
    auto *state = [self stripStateForKind:kind id:identifier];
    if (!state)
        return;
    auto &strip = state->values;
    strip.inputLeft = left;
    strip.inputRight = right;
    strip.mainInputRight = right;
    strip.stereo = right >= 0;
    strip.meterStereo = strip.stereo;
    if (!strip.altSelected) {
        strip.activeInputLeft = left;
        strip.activeInputRight = right;
    }
}

- (BOOL)setAltInputLeft:(NSInteger)left right:(NSInteger)right kind:(NSInteger)kind id:(NSInteger)identifier

{
    auto *state = [self stripStateForKind:kind id:identifier];
    if (!state)
        return NO;
    auto &strip = state->values;
    strip.altInputLeft = left;
    strip.altInputRight = right;
    if (strip.altSelected) {
        strip.activeInputLeft = left;
        strip.activeInputRight = right;
    }
    return YES;
}

- (BOOL)setInputSelectionUsingAlt:(BOOL)alt kind:(NSInteger)kind id:(NSInteger)identifier

{
    auto *state = [self stripStateForKind:kind id:identifier];
    if (!state)
        return NO;
    auto &strip = state->values;
    strip.altSelected = alt;
    strip.usingAltInput = alt;
    strip.activeInputLeft = alt ? strip.altInputLeft : strip.inputLeft;
    strip.activeInputRight = alt ? strip.altInputRight : strip.inputRight;
    strip.stereo = strip.activeInputRight >= 0;
    strip.meterStereo = strip.stereo;
    return YES;
}

- (void)setLowCutOn:(BOOL)value hz:(float)hz kind:(NSInteger)kind id:(NSInteger)identifier

{
    auto *state = [self stripStateForKind:kind id:identifier];
    if (!state)
        return;
    state->values.lowCut = value;
    state->values.lowCutHz = hz;
}

- (void)setLowCutSlope:(NSInteger)value kind:(NSInteger)kind id:(NSInteger)identifier
{
    auto *state = [self stripStateForKind:kind id:identifier];
    if (!state)
        return;
    state->values.lowCutSlope = value;
}

- (void)setHighCutOn:(BOOL)value hz:(float)hz kind:(NSInteger)kind id:(NSInteger)identifier

{
    auto *state = [self stripStateForKind:kind id:identifier];
    if (!state)
        return;
    state->values.highCut = value;
    state->values.highCutHz = hz;
}

- (void)setHighCutSlope:(NSInteger)value kind:(NSInteger)kind id:(NSInteger)identifier
{
    auto *state = [self stripStateForKind:kind id:identifier];
    if (!state)
        return;
    state->values.highCutSlope = value;
}

- (void)setDelayEnabled:(BOOL)value kind:(NSInteger)kind id:(NSInteger)identifier
{
    auto *state = [self stripStateForKind:kind id:identifier];
    if (!state)
        return;
    state->values.delayEnabled = value;
}

- (void)setDelayMilliseconds:(float)value kind:(NSInteger)kind id:(NSInteger)identifier

{
    auto *state = [self stripStateForKind:kind id:identifier];
    if (!state)
        return;
    state->values.delayMs = value;
}

- (NSArray<NSString *> *)processingOrders
{
    return @[@"GEDI", @"GEID", @"GDEI", @"GIDE", @"EGDI", @"DEGI"];
}

- (BOOL)setProcessOrder:(NSInteger)order forChannelID:(NSInteger)identifier
{
    auto *state = [self stripStateForKind:channelKind id:identifier];
    if (!state)
        return NO;
    if (!containsIndex(order, [self processingOrders].count))
        return NO;
    state->values.processOrder = order;
    return YES;
}

- (float)tapWidthForChannelID:(NSInteger)identifier
{
    auto *state = [self stripStateForKind:channelKind id:identifier];
    return state ? state->tapWidth : 100;
}

- (BOOL)setTapWidth:(float)width forChannelID:(NSInteger)identifier
{
    auto *state = [self stripStateForKind:channelKind id:identifier];
    if (!state)
        return NO;
    state->tapWidth = width;
    return YES;
}

- (BOOL)tapEqEnabledForChannelID:(NSInteger)identifier
{
    auto *state = [self stripStateForKind:channelKind id:identifier];
    return state && state->tapEq;
}

- (BOOL)setTapEqEnabled:(BOOL)enabled forChannelID:(NSInteger)identifier
{
    auto *state = [self stripStateForKind:channelKind id:identifier];
    if (!state)
        return NO;
    state->tapEq = enabled;
    return YES;
}

- (void)getTapEqBand:(NSInteger)band forChannelID:(NSInteger)identifier
    frequency:(float *)frequency gain:(float *)gain quality:(float *)quality

{
    auto *state = [self stripStateForKind:channelKind id:identifier];
    if (!state)
        return;
    if (!containsIndex(band, state->tapBands.size()))
        return;
    const auto &values = state->tapBands[band];
    *frequency = values[0];
    *gain = values[1];
    *quality = values[2];
}

- (BOOL)setTapEqBand:(NSInteger)band forChannelID:(NSInteger)identifier
    frequency:(float)frequency gain:(float)gain quality:(float)quality

{
    auto *state = [self stripStateForKind:channelKind id:identifier];
    if (!state)
        return NO;
    if (!containsIndex(band, state->tapBands.size()))
        return NO;
    state->tapBands[band] = { frequency, gain, quality };
    return YES;
}

- (BOOL)setTapPoint:(NSInteger)tap forChannelID:(NSInteger)identifier
{
    auto *state = [self stripStateForKind:channelKind id:identifier];
    if (!state)
        return NO;
    state->values.tapPoint = tap;
    return YES;
}

- (NSInteger)transferChannelFromKind:(NSInteger)sourceKind id:(NSInteger)sourceID
    targets:(const SCMobileTransferTarget * _Nullable)targets count:(NSInteger)targetCount scope:(uint32_t)scope

{
    return 0;
}

- (SCMobileSend)sendForKind:(NSInteger)kind id:(NSInteger)identifier bus:(NSInteger)bus
{
    return [self sendForKind:kind id:identifier destinationKind:busKind destinationID:bus];
}

- (void)setSendEnabled:(BOOL)enabled levelDb:(float)levelDb pre:(BOOL)pre kind:(NSInteger)kind id:(NSInteger)identifier bus:(NSInteger)bus

{
    [self setSendEnabled:enabled levelDb:levelDb pre:pre kind:kind id:identifier destinationKind:busKind destinationID:bus];
}

- (SCMobileSend)sendForKind:(NSInteger)kind id:(NSInteger)identifier destinationKind:(NSInteger)destinationKind destinationID:(NSInteger)destinationID

{
    if (![self stripStateForKind:kind id:identifier] || ![self stripStateForKind:destinationKind id:destinationID])
        return defaultSend(destinationKind, destinationID);
    return [self sendStateForKind:kind id:identifier destinationKind:destinationKind destinationID:destinationID];
}

- (void)setSendEnabled:(BOOL)enabled levelDb:(float)levelDb pre:(BOOL)pre kind:(NSInteger)kind id:(NSInteger)identifier
    destinationKind:(NSInteger)destinationKind destinationID:(NSInteger)destinationID

{
    if (![self stripStateForKind:kind id:identifier] || ![self stripStateForKind:destinationKind id:destinationID])
        return;
    auto &send = [self sendStateForKind:kind id:identifier destinationKind:destinationKind destinationID:destinationID];
    send.enabled = enabled;
    send.levelDb = levelDb;
    send.pre = pre;
}

- (BOOL)setSendMode:(SCMobileSendMode)mode kind:(NSInteger)kind id:(NSInteger)identifier
    destinationKind:(NSInteger)destinationKind destinationID:(NSInteger)destinationID

{
    if (![self stripStateForKind:kind id:identifier] || ![self stripStateForKind:destinationKind id:destinationID])
        return NO;
    auto &send = [self sendStateForKind:kind id:identifier destinationKind:destinationKind destinationID:destinationID];
    send.isGroup = mode == SCMobileSendModeGroup;
    send.pre = mode == SCMobileSendModeTap;
    return YES;
}

- (BOOL)setSendPan:(float)pan kind:(NSInteger)kind id:(NSInteger)identifier
    destinationKind:(NSInteger)destinationKind destinationID:(NSInteger)destinationID

{
    if (![self stripStateForKind:kind id:identifier] || ![self stripStateForKind:destinationKind id:destinationID])
        return NO;
    auto &send = [self sendStateForKind:kind id:identifier destinationKind:destinationKind destinationID:destinationID];
    send.pan = pan;
    return YES;
}

- (BOOL)setSendPanLink:(SCMobileSendPanLink)link kind:(NSInteger)kind id:(NSInteger)identifier
    destinationKind:(NSInteger)destinationKind destinationID:(NSInteger)destinationID

{
    if (![self stripStateForKind:kind id:identifier] || ![self stripStateForKind:destinationKind id:destinationID])
        return NO;
    auto &send = [self sendStateForKind:kind id:identifier destinationKind:destinationKind destinationID:destinationID];
    send.panLink = link;
    return YES;
}

- (BOOL)setSendIgnoreMute:(BOOL)enabled kind:(NSInteger)kind id:(NSInteger)identifier
    destinationKind:(NSInteger)destinationKind destinationID:(NSInteger)destinationID

{
    if (![self stripStateForKind:kind id:identifier] || ![self stripStateForKind:destinationKind id:destinationID])
        return NO;
    auto &send = [self sendStateForKind:kind id:identifier destinationKind:destinationKind destinationID:destinationID];
    send.ignoreMute = enabled;
    return YES;
}

- (void)setProcessingEnabled:(BOOL)enabled block:(NSInteger)block kind:(NSInteger)kind id:(NSInteger)identifier

{
    auto *state = [self stripStateForKind:kind id:identifier];
    if (!state)
        return;
    switch (block) {
        case 0: state->values.gate = enabled; break;
        case 1: state->values.eq = enabled; break;
        case 2: state->values.dynamics = enabled; break;
        default: break;
    }
}

- (void)setProcessorMix:(float)value block:(NSInteger)block kind:(NSInteger)kind id:(NSInteger)identifier

{
    auto *state = [self stripStateForKind:kind id:identifier];
    if (!state)
        return;
    if (block == 1)
        state->values.eqMix = value;
    else if (block == 2)
        state->values.dynamicsMix = value;
}

- (void)setDynamicsGain:(float)value kind:(NSInteger)kind id:(NSInteger)identifier
{
    auto *state = [self stripStateForKind:kind id:identifier];
    if (!state)
        return;
    state->values.dynamicsGain = value;
}

- (BOOL)readDynamicsCurveForBlock:(NSInteger)block kind:(NSInteger)kind id:(NSInteger)identifier
    inputs:(const float *)inputs outputs:(float *)outputs count:(NSInteger)count

{
    if (![self stripStateForKind:kind id:identifier] || count <= 0)
        return NO;
    std::copy_n(inputs, count, outputs);
    return YES;
}

- (SCMobileSidechain)sidechainForBlock:(NSInteger)block kind:(NSInteger)kind id:(NSInteger)identifier

{
    auto *state = [self stripStateForKind:kind id:identifier];
    return state && containsIndex(block, state->sidechains.size()) ? state->sidechains[block] : SCMobileSidechain { 0, 0, 0, 0, 1000, 1 };
}

- (BOOL)setSidechainSourceKind:(NSInteger)sourceKind sourceID:(NSInteger)sourceID
    block:(NSInteger)block kind:(NSInteger)kind id:(NSInteger)identifier

{
    auto *state = [self stripStateForKind:kind id:identifier];
    if (!state)
        return NO;
    if (!containsIndex(block, state->sidechains.size()))
        return NO;
    auto &sidechain = state->sidechains[block];
    sidechain.sourceKind = sourceKind;
    sidechain.sourceID = sourceID;
    return YES;
}

- (void)setSidechainTap:(NSInteger)tap block:(NSInteger)block kind:(NSInteger)kind id:(NSInteger)identifier

{
    auto *state = [self stripStateForKind:kind id:identifier];
    if (!state)
        return;
    if (containsIndex(block, state->sidechains.size()))
        state->sidechains[block].tap = tap;
}

- (void)setSidechainFilter:(NSInteger)filter frequency:(float)frequency q:(float)q
    block:(NSInteger)block kind:(NSInteger)kind id:(NSInteger)identifier

{
    auto *state = [self stripStateForKind:kind id:identifier];
    if (!state)
        return;
    if (!containsIndex(block, state->sidechains.size()))
        return;
    auto &sidechain = state->sidechains[block];
    sidechain.filter = filter;
    sidechain.frequency = frequency;
    sidechain.q = q;
}

- (SCMobileCrossover)crossoverForKind:(NSInteger)kind id:(NSInteger)identifier
{
    auto *state = [self stripStateForKind:kind id:identifier];
    return state ? state->crossover : SCMobileCrossover { 0, 1000, 1, 0 };
}

- (void)setCrossoverMode:(NSInteger)mode frequency:(float)frequency q:(float)q depth:(float)depth
    kind:(NSInteger)kind id:(NSInteger)identifier
{
    auto *state = [self stripStateForKind:kind id:identifier];
    if (!state)
        return;
    state->crossover = { mode, frequency, q, depth };
}

- (NSArray<SCMobileParameter *> *)processorParametersForBlock:(NSInteger)block kind:(NSInteger)kind id:(NSInteger)identifier

{
    auto *state = [self stripStateForKind:kind id:identifier];
    if (!state || !containsIndex(block, state->parameters.size()))
        return @[];
    auto *parameters = [NSMutableArray<SCMobileParameter *> array];
    const auto &values = state->parameters[block];
    if (block == 1) {
        NSArray<NSString *> *names = @[@"l", @"1", @"2", @"3", @"4", @"5", @"6", @"h"];
        for (NSUInteger band = 0; band < names.count; ++band) {
            NSString *prefix = names[band];
            addParameter(parameters, values, [prefix stringByAppendingString:@"f"], @"Frequency", @"Hz", 20, 20000, eqFrequencies[band]);
            addParameter(parameters, values, [prefix stringByAppendingString:@"g"], @"Gain", @"dB", -15, 15, 0);
            addParameter(parameters, values, [prefix stringByAppendingString:@"q"], @"Q", @"", 0.442f, 10, 1);
        }
    } else if (block == 0 || block == 2) {
        addParameter(parameters, values, @"threshold", @"Threshold", @"dB", -80, 0, -30);
        addParameter(parameters, values, @"ratio", @"Ratio", @"", 1, 20, 3);
        addParameter(parameters, values, @"attack", @"Attack", @"ms", 1, 250, 10);
        addParameter(parameters, values, @"release", @"Release", @"ms", 10, 2000, 100);
    } else {
        addParameter(parameters, values, @"tilt", @"Tilt", @"dB", -12, 12, 0);
    }
    return parameters;
}

- (void)setProcessorValue:(float)value parameter:(NSInteger)parameter block:(NSInteger)block kind:(NSInteger)kind id:(NSInteger)identifier

{
    auto *state = [self stripStateForKind:kind id:identifier];
    if (!state)
        return;
    NSArray<SCMobileParameter *> *parameters = [self processorParametersForBlock:block kind:kind id:identifier];
    if (containsIndex(parameter, parameters.count)) {
        SCMobileParameter *entry = parameters[parameter];
        state->parameters[block][parameter] = std::clamp(value, entry.minimum, entry.maximum);
    }
}

- (void)setProcessorPosition:(float)position parameter:(NSInteger)parameter block:(NSInteger)block kind:(NSInteger)kind id:(NSInteger)identifier

{
    NSArray<SCMobileParameter *> *parameters = [self processorParametersForBlock:block kind:kind id:identifier];
    if (containsIndex(parameter, parameters.count)) {
        SCMobileParameter *entry = parameters[parameter];
        [self setProcessorValue:entry.minimum + position * (entry.maximum - entry.minimum)
                      parameter:parameter block:block kind:kind id:identifier];
    }
}

- (NSInteger)selectedModelForBlock:(NSInteger)block kind:(NSInteger)kind id:(NSInteger)identifier
{
    auto *state = [self stripStateForKind:kind id:identifier];
    return state && containsIndex(block, state->models.size()) ? state->models[block] : 0;
}

- (void)setModel:(NSInteger)model block:(NSInteger)block kind:(NSInteger)kind id:(NSInteger)identifier
{
    auto *state = [self stripStateForKind:kind id:identifier];
    if (!state)
        return;
    if (containsIndex(block, state->models.size()) && containsIndex(model, [self modelsForBlock:block kind:kind].count)) {
        state->models[block] = model;
        state->parameters[block].clear();
    }
}

- (NSArray<SCMobileModel *> *)modelsForBlock:(NSInteger)block kind:(NSInteger)kind
{
    switch (block) {
        case 0: return @[sampleModel(0, @"GATE", @"Gate"), sampleModel(1, @"EXP", @"Expander")];
        case 1: return @[sampleModel(0, @"STD", @"Standard EQ")];
        case 2: return @[sampleModel(0, @"COMP", @"Compressor"), sampleModel(1, @"LIM", @"Limiter")];
        case 3: return @[sampleModel(0, @"TILT", @"Tilt EQ")];
        default: return @[];
    }
}

- (NSInteger)fxSlotCount
{
    return fxCount;
}

- (SCMobileFx)fxSlotAtIndex:(NSInteger)slot
{
    return containsIndex(slot, _fx.size()) ? _fx[slot] : SCMobileFx {};
}

- (NSString *)fxSlotNameAtIndex:(NSInteger)slot
{
    NSInteger index = [self fxSlotAtIndex:slot].model;
    auto *models = sampleFxModels();
    return containsIndex(index, models.count) ? models[index].name : @"";
}

- (NSArray<SCMobileModel *> *)fxModelsForSlot:(NSInteger)slot
{
    return containsIndex(slot, _fx.size()) ? sampleFxModels() : @[];
}

- (BOOL)setFxModel:(NSInteger)model slot:(NSInteger)slot
{
    if (!containsIndex(slot, _fx.size()) || !containsIndex(model, sampleFxModels().count))
        return NO;
    _fx[slot].model = model;
    _fxValues[slot].clear();
    return YES;
}

- (NSArray<NSNumber *> *)fxSlotReservationsForKind:(NSInteger)kind id:(NSInteger)identifier post:(BOOL)post

{
    SCMobileInsert insert = [self insertPost:post kind:kind id:identifier];
    return insert.slot >= 0 ? @[@(insert.slot)] : @[];
}

- (NSInteger)insertBuiltInFxModel:(NSInteger)model kind:(NSInteger)kind id:(NSInteger)identifier post:(BOOL)post

{
    if (![self stripStateForKind:kind id:identifier] || model <= 0)
        return -1;
    for (NSInteger slot = 0; slot < fxCount; ++slot) {
        if (_fx[slot].model == 0 && [self setFxModel:model slot:slot]) {
            [self setInsertSlot:slot enabled:YES post:post kind:kind id:identifier];
            return slot;
        }
    }
    return -1;
}

- (BOOL)assignLoadedFxSlot:(NSInteger)slot kind:(NSInteger)kind id:(NSInteger)identifier post:(BOOL)post

{
    if (!containsIndex(slot, _fx.size()) || _fx[slot].model == 0 || ![self stripStateForKind:kind id:identifier])
        return NO;
    [self setInsertSlot:slot enabled:YES post:post kind:kind id:identifier];
    return YES;
}

- (void)setFxBypassed:(BOOL)value slot:(NSInteger)slot
{
    if (containsIndex(slot, _fx.size()))
        _fx[slot].bypassed = value;
}

- (void)setFxMix:(float)value slot:(NSInteger)slot
{
    if (containsIndex(slot, _fx.size()))
        _fx[slot].mix = value;
}

- (NSArray<SCMobileParameter *> *)fxParametersForSlot:(NSInteger)slot
{
    if (!containsIndex(slot, _fx.size()) || _fx[slot].model == 0)
        return @[];
    auto *parameters = [NSMutableArray<SCMobileParameter *> array];
    const auto &values = _fxValues[slot];
    switch (_fx[slot].model) {
        case 1:
            addParameter(parameters, values, @"size", @"Size", @"%", 0, 100, 40);
            addParameter(parameters, values, @"decay", @"Decay", @"s", 0.1f, 10, 2);
            break;
        case 2:
            addParameter(parameters, values, @"time", @"Time", @"ms", 20, 2000, 350);
            addParameter(parameters, values, @"feedback", @"Feedback", @"%", 0, 100, 30);
            break;
        case 3:
            addParameter(parameters, values, @"rate", @"Rate", @"Hz", 0.1f, 8, 1);
            addParameter(parameters, values, @"depth", @"Depth", @"%", 0, 100, 50);
            break;
    }
    return parameters;
}

- (void)setFxParameterPosition:(float)position parameter:(NSInteger)parameter slot:(NSInteger)slot

{
    NSArray<SCMobileParameter *> *parameters = [self fxParametersForSlot:slot];
    if (containsIndex(parameter, parameters.count)) {
        SCMobileParameter *entry = parameters[parameter];
        _fxValues[slot][parameter] = entry.minimum + std::clamp(position, 0.0f, 1.0f) * (entry.maximum - entry.minimum);
    }
}

- (float)fxTapTempoPeriodAtIndex:(NSInteger)slot
{
    if (!containsIndex(slot, _fx.size()) || _fx[slot].model != 2)
        return 0;
    return _fxTempo[slot] > 0 ? _fxTempo[slot] : 350;
}

- (BOOL)setFxTapTempoInterval:(float)milliseconds slot:(NSInteger)slot
{
    if (!containsIndex(slot, _fx.size()) || _fx[slot].model != 2)
        return NO;
    _fxTempo[slot] = std::clamp(milliseconds, 20.0f, 2000.0f);
    _fxValues[slot][0] = _fxTempo[slot];
    return YES;
}

- (NSInteger)fxTapTempoSlotForInsertPost:(BOOL)post kind:(NSInteger)kind id:(NSInteger)identifier

{
    SCMobileInsert insert = [self insertPost:post kind:kind id:identifier];
    return insert.enabled && [self fxTapTempoPeriodAtIndex:insert.slot] > 0 ? insert.slot : -1;
}

- (void)resetFxParametersForSlot:(NSInteger)slot
{
    if (containsIndex(slot, _fx.size())) {
        _fxValues[slot].clear();
        _fxTempo[slot] = 0;
    }
}

- (void)resetFxParameter:(NSInteger)parameter slot:(NSInteger)slot
{
    if (containsIndex(slot, _fx.size())) {
        _fxValues[slot].erase(parameter);
        if (parameter == 0)
            _fxTempo[slot] = 0;
    }
}

- (SCMobileInsert)insertPost:(BOOL)post kind:(NSInteger)kind id:(NSInteger)identifier
{
    auto *state = [self stripStateForKind:kind id:identifier];
    return state ? state->inserts[post ? 1 : 0] : SCMobileInsert { -1, 0, false, 0, 0 };
}

- (BOOL)applyInsertCustomizationPost:(BOOL)post kind:(NSInteger)kind id:(NSInteger)identifier

{
    return NO;
}

- (void)setInsertSlot:(NSInteger)slot enabled:(BOOL)enabled post:(BOOL)post kind:(NSInteger)kind id:(NSInteger)identifier

{
    auto *state = [self stripStateForKind:kind id:identifier];
    if (!state)
        return;
    auto &insert = state->inserts[post ? 1 : 0];
    if (insert.enabled && containsIndex(insert.slot, _fx.size()))
        --_fx[insert.slot].users;
    insert.slot = enabled && containsIndex(slot, _fx.size()) ? slot : -1;
    insert.enabled = insert.slot >= 0;
    if (insert.enabled)
        ++_fx[insert.slot].users;
}

- (BOOL)setPostInsertMode:(NSInteger)mode kind:(NSInteger)kind id:(NSInteger)identifier

{
    auto *state = [self stripStateForKind:kind id:identifier];
    if (!state)
        return NO;
    state->inserts[1].mode = mode;
    return YES;
}

- (BOOL)setPostInsertEnabled:(BOOL)enabled kind:(NSInteger)kind id:(NSInteger)identifier

{
    auto *state = [self stripStateForKind:kind id:identifier];
    if (!state)
        return NO;
    auto &insert = state->inserts[1];
    if (insert.mode == 0 && containsIndex(insert.slot, _fx.size()) && insert.enabled != enabled)
        _fx[insert.slot].users += enabled ? 1 : -1;
    insert.enabled = enabled;
    return YES;
}

- (BOOL)setAutomixWeight:(float)weight kind:(NSInteger)kind id:(NSInteger)identifier

{
    auto *state = [self stripStateForKind:kind id:identifier];
    if (!state)
        return NO;
    state->inserts[1].weightDb = weight;
    return YES;
}

- (BOOL)automixEnabledForGroup:(NSInteger)group
{
    return containsIndex(group, 2) && _automix[group];
}

- (void)setAutomixEnabled:(BOOL)enabled group:(NSInteger)group
{
    if (containsIndex(group, 2))
        _automix[group] = enabled;
}

- (SCMobileConsoleSetup)consoleSetup
{
    return _console;
}

- (void)setConsoleOption:(SCMobileConsoleOption)option enabled:(BOOL)enabled
{
    switch (option) {
        case SCMobileConsoleOptionOutputProtection: _console.outputProtection = enabled; break;
        case SCMobileConsoleOptionInputSelectOverride: _console.inputSelectOverride = enabled; break;
        case SCMobileConsoleOptionDcaMuteGroups: _console.dcaMuteGroups = enabled; break;
        case SCMobileConsoleOptionMuteOverride: _console.muteOverride = enabled; break;
        case SCMobileConsoleOptionStartupMainMute: _console.startupMainMute = enabled; break;
        case SCMobileConsoleOptionChannelSoloAfterFader: _console.channelSoloAfterFader = enabled; break;
        case SCMobileConsoleOptionBusSoloAfterFader: _console.busSoloAfterFader = enabled; break;
        case SCMobileConsoleOptionMainSoloAfterFader: _console.mainSoloAfterFader = enabled; break;
        case SCMobileConsoleOptionMatrixSoloAfterFader: _console.matrixSoloAfterFader = enabled; break;
    }
}

- (void)setMainLinkMode:(NSInteger)mode
{
    _console.mainLinkMode = mode;
}

- (void)setOutputCeilingDb:(float)ceiling
{
    _console.outputCeilingDb = ceiling;
}

- (void)clearOutputClipEvents
{
    _console.outputClipEvents = 0;
}

- (void)setGlobalInputAlt:(BOOL)alt
{
    _console.globalAlt = alt;
    for (NSInteger kind = channelKind; kind <= auxKind; ++kind)
        for (const auto &state : _strips[kind])
            if (state.followsGlobalInput)
                [self setInputSelectionUsingAlt:alt kind:kind id:state.values.id];
}

- (BOOL)followsGlobalInputForKind:(NSInteger)kind id:(NSInteger)identifier
{
    auto *state = [self stripStateForKind:kind id:identifier];
    return state && state->followsGlobalInput;
}

- (void)setFollowsGlobalInput:(BOOL)enabled kind:(NSInteger)kind id:(NSInteger)identifier

{
    auto *state = [self stripStateForKind:kind id:identifier];
    if (!state)
        return;
    state->followsGlobalInput = enabled;
    if (enabled)
        [self setInputSelectionUsingAlt:_console.globalAlt kind:kind id:identifier];
}

- (BOOL)applyStartupMainMute
{
    return NO;
}

- (NSInteger)groupCountForKind:(NSInteger)kind
{
    return containsIndex(kind, groupCounts.size()) ? groupCounts[kind] : 0;
}

- (SCMobileGroup)groupForKind:(NSInteger)kind index:(NSInteger)index
{
    auto *group = [self groupStateForKind:kind index:index];
    return group ? *group : SCMobileGroup {};
}

- (NSString *)groupNameForKind:(NSInteger)kind index:(NSInteger)index
{
    return [self groupStateForKind:kind index:index] ? _groupNames[kind][index] : @"";
}

- (void)setGroupName:(NSString *)value kind:(NSInteger)kind index:(NSInteger)index
{
    if ([self groupStateForKind:kind index:index])
        _groupNames[kind][index] = [value copy];
}

- (void)setGroupFader:(float)value kind:(NSInteger)kind index:(NSInteger)index
{
    if (auto *group = [self groupStateForKind:kind index:index])
        group->faderDb = value;
}

- (void)setGroupMute:(BOOL)value kind:(NSInteger)kind index:(NSInteger)index
{
    if (auto *group = [self groupStateForKind:kind index:index])
        group->muted = value;
}

- (void)setGroupSolo:(BOOL)value kind:(NSInteger)kind index:(NSInteger)index
{
    if (auto *group = [self groupStateForKind:kind index:index])
        group->solo = value;
}

- (BOOL)isGroupMemberForKind:(NSInteger)kind id:(NSInteger)identifier groupKind:(NSInteger)groupKind groupIndex:(NSInteger)groupIndex

{
    auto *state = [self stripStateForKind:kind id:identifier];
    return state && [self groupStateForKind:groupKind index:groupIndex] && state->groupMembership[groupKind][groupIndex];
}

- (void)setGroupMembership:(BOOL)value kind:(NSInteger)kind id:(NSInteger)identifier groupKind:(NSInteger)groupKind groupIndex:(NSInteger)groupIndex

{
    auto *state = [self stripStateForKind:kind id:identifier];
    if (!state)
        return;
    if ([self groupStateForKind:groupKind index:groupIndex])
        state->groupMembership[groupKind][groupIndex] = value;
}

- (SCMobileOutput)outputSourceForPort:(NSInteger)port
{
    return containsIndex(port, _outputs.size()) ? _outputs[port] : SCMobileOutput { -1, 0, 0 };
}

- (BOOL)setOutputForPort:(NSInteger)port kind:(NSInteger)kind index:(NSInteger)index side:(NSInteger)side

{
    if (!containsIndex(port, _outputs.size()))
        return NO;
    _outputs[port] = { kind, index, side };
    return YES;
}

- (void)muteOutputStrips
{
    for (NSInteger kind = busKind; kind <= matrixKind; ++kind)
        for (auto &channel : _strips[kind])
            channel.values.muted = true;
}

- (NSString *)showName
{
    return _previewTitle;
}

- (void)setShowName:(NSString *)name
{
    _previewTitle = [name copy];
}

- (NSArray<SCMobileLayer *> *)surfaceLayersForSection:(NSInteger)section
{
    return containsIndex(section, 3) ? _layers[section] : @[];
}

- (BOOL)toggleSurfaceSpillKind:(NSInteger)kind index:(NSInteger)index sourceKind:(NSInteger)sourceKind sourceID:(NSInteger)sourceID

{
    return NO;
}

- (void)endSurfaceSpill
{
}

- (nullable SCMobileLayer *)surfaceSpill
{
    return nil;
}

- (NSInteger)surfaceLayerSlotLimit
{
    return slotLimit;
}

- (NSString *)surfaceLayerSelectedIDForSection:(NSInteger)section
{
    return containsIndex(section, 3) ? _layerSelection[section] : @"";
}

- (NSInteger)surfaceLayerOffsetForSection:(NSInteger)section
{
    return containsIndex(section, _layerOffsets.size()) ? _layerOffsets[section] : 0;
}

- (BOOL)setSurfaceLayerSelection:(NSString *)layerID section:(NSInteger)section offset:(NSInteger)offset

{
    if (![self layerForSection:section identifier:layerID])
        return NO;
    _layerSelection[section] = [layerID copy];
    _layerOffsets[section] = offset;
    return YES;
}

- (BOOL)setSurfaceLayerSlot:(NSInteger)slot section:(NSInteger)section layerID:(NSString *)layerID
                       kind:(SCMobileFaderKind)kind stripKind:(NSInteger)stripKind id:(NSInteger)identifier

{
    return [self setSurfaceLayerSlot:slot section:section layerID:layerID kind:kind stripKind:stripKind
                                  id:identifier destinationKind:0 destinationID:0 destinationControls:NO];
}

- (BOOL)setSurfaceLayerSlot:(NSInteger)slot section:(NSInteger)section layerID:(NSString *)layerID
                       kind:(SCMobileFaderKind)kind stripKind:(NSInteger)stripKind id:(NSInteger)identifier
            destinationKind:(NSInteger)destinationKind destinationID:(NSInteger)destinationID
         destinationControls:(BOOL)destinationControls

{
    auto *item = [self layerForSection:section identifier:layerID];
    if (!item || !containsIndex(slot, slotLimit))
        return NO;
    NSMutableArray<SCMobileFader *> *slots = [item.slots mutableCopy];
    while (!containsIndex(slot, slots.count))
        [slots addObject:[SCMobileFader new]];
    auto *fader = [SCMobileFader new];
    fader.kind = kind;
    fader.stripKind = stripKind;
    fader.identifier = identifier;
    fader.destinationKind = destinationKind;
    fader.destinationID = destinationID;
    fader.usesDestinationCustomization = destinationControls;
    slots[slot] = fader;
    item.slots = slots;
    item.hasFactoryOverride = YES;
    return YES;
}

- (BOOL)swapSurfaceLayerSlots:(NSString *)layerID section:(NSInteger)section first:(NSInteger)first second:(NSInteger)second

{
    auto *item = [self layerForSection:section identifier:layerID];
    if (!item || !containsIndex(first, item.slots.count) || !containsIndex(second, item.slots.count))
        return NO;
    NSMutableArray<SCMobileFader *> *slots = [item.slots mutableCopy];
    [slots exchangeObjectAtIndex:first withObjectAtIndex:second];
    item.slots = slots;
    item.hasFactoryOverride = YES;
    return YES;
}

- (BOOL)clearSurfaceLayer:(NSString *)layerID section:(NSInteger)section

{
    auto *item = [self layerForSection:section identifier:layerID];
    if (!item)
        return NO;
    item.slots = @[];
    item.hasFactoryOverride = YES;
    return YES;
}

- (BOOL)renameSurfaceLayer:(NSString *)layerID section:(NSInteger)section name:(NSString *)name

{
    auto *item = [self layerForSection:section identifier:layerID];
    if (!item)
        return NO;
    item.title = [name copy];
    item.hasFactoryOverride = YES;
    return YES;
}

- (BOOL)restoreSurfaceLayer:(NSString *)layerID section:(NSInteger)section

{
    auto *item = [self layerForSection:section identifier:layerID];
    if (!item)
        return NO;
    for (SCMobileLayer *original in factoryLayers(section)) {
        if ([original.identifier isEqualToString:layerID]) {
            item.slots = original.slots;
            item.title = original.title;
            item.hasFactoryOverride = NO;
            return YES;
        }
    }
    return NO;
}

- (NSArray<NSString *> *)sceneNames
{
    auto *names = [NSMutableArray<NSString *> arrayWithCapacity:_scenes.count];
    for (SCMobileSceneInfo *scene in _scenes)
        [names addObject:scene.name];
    return names;
}

- (nullable SCMobileSceneInfo *)sceneInfoAtIndex:(NSInteger)index
{
    return containsIndex(index, _scenes.count) ? _scenes[index] : nil;
}

- (nullable SCMobileSceneScope *)sceneScopeAtIndex:(NSInteger)index
{
    return [self sceneInfoAtIndex:index].scope;
}

- (SCMobileSceneScope *)partialSceneScope
{
    return [SCMobileSceneScope new];
}

- (BOOL)setSceneScope:(SCMobileSceneScope *)scope index:(NSInteger)index
{
    auto *scene = [self sceneInfoAtIndex:index];
    if (!scene)
        return NO;
    scene.scope = scope;
    return YES;
}

- (NSInteger)addScene:(NSString *)name
{
    return [self addScene:name scope:nil];
}

- (NSInteger)addScene:(NSString *)name scope:(nullable SCMobileSceneScope *)scope
{
    auto *scene = [SCMobileSceneInfo new];
    scene.name = [name copy];
    scene.notes = @"";
    scene.origin = @"";
    scene.target = @"";
    scene.scope = scope ?: [self partialSceneScope];
    [_scenes addObject:scene];
    return _scenes.count - 1;
}

- (void)updateSceneAtIndex:(NSInteger)index
{
}

- (BOOL)updateSceneAtIndex:(NSInteger)index scope:(nullable SCMobileSceneScope *)scope
{
    return scope ? [self setSceneScope:scope index:index] : [self sceneInfoAtIndex:index] != nil;
}

- (void)deleteSceneAtIndex:(NSInteger)index
{
    if (containsIndex(index, _scenes.count))
        [_scenes removeObjectAtIndex:index];
}

- (BOOL)setSceneMetadataAtIndex:(NSInteger)index name:(NSString *)name notes:(NSString *)notes
                    fadeSeconds:(double)fadeSeconds skip:(BOOL)skip link:(BOOL)link

{
    auto *scene = [self sceneInfoAtIndex:index];
    if (!scene)
        return NO;
    scene.name = [name copy];
    scene.notes = [notes copy];
    scene.fadeSeconds = fadeSeconds;
    scene.skip = skip;
    scene.link = link;
    return YES;
}

- (BOOL)moveSceneFrom:(NSInteger)from to:(NSInteger)to
{
    if (!containsIndex(from, _scenes.count) || !containsIndex(to, _scenes.count))
        return NO;
    auto *scene = _scenes[from];
    [_scenes removeObjectAtIndex:from];
    [_scenes insertObject:scene atIndex:to];
    return YES;
}

- (nullable NSString *)recallSceneAtIndex:(NSInteger)index
{
    return @"Scene recall requires the full mixer.";
}

- (nullable NSString *)recallSceneAtIndex:(NSInteger)index scope:(SCMobileSceneScope *)scope
                      ignoreGlobalSafes:(BOOL)ignoreSafes
{
    return @"Scene recall requires the full mixer.";
}

- (nullable NSString *)restoreSceneAtIndex:(NSInteger)index
{
    return @"Scene recall requires the full mixer.";
}

- (BOOL)readResponseForKind:(NSInteger)kind id:(NSInteger)identifier block:(NSInteger)block
    frequencies:(const double *)frequencies response:(double *)response count:(NSInteger)count sampleRate:(double)sampleRate

{
    auto *strip = [self stripStateForKind:kind id:identifier];
    if (!strip || count <= 0)
        return NO;
    std::fill_n(response, count, 0.0);
    if (block != 1)
        return YES;

    // Draw the EQ controls as a preview curve. This never filters audio.
    const auto &values = strip->parameters[1];
    for (NSInteger band = 0; band < static_cast<NSInteger>(eqFrequencies.size()); ++band) {
        const auto frequency = values.find(band * 3);
        const auto gain = values.find(band * 3 + 1);
        const auto width = values.find(band * 3 + 2);
        if (gain == values.end() || gain->second == 0)
            continue;
        const double center = frequency == values.end() ? eqFrequencies[band] : frequency->second;
        const double q = width == values.end() ? 1.0 : width->second;
        for (NSInteger point = 0; point < count; ++point) {
            const double distance = std::log2(std::max(20.0, frequencies[point]) / center) * q;
            response[point] += gain->second * std::exp(-distance * distance);
        }
    }
    return YES;
}

@end

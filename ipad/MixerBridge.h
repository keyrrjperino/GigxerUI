#import <Foundation/Foundation.h>
#include <stdbool.h>

NS_ASSUME_NONNULL_BEGIN

// Strip kinds are channel 0, aux 1, bus 2, main 3, matrix 4.
// Channel IDs survive reordering. List indices and physical ports are zero-based.
typedef struct {
    NSInteger id;
    float faderDb, pan, width, trimDb, balanceDb, lowCutHz, highCutHz, delayMs;
    float inputPeak, outputPeak;
    float inputPeakLeft, inputPeakRight, outputPeakLeft, outputPeakRight;
    float trimPeakLeft, trimPeakRight;
    bool meterStereo;
    float dynamicsReductionDb, gateReductionDb, gateDetectorDb, dynamicsDetectorDb;
    float eqMix, dynamicsMix, dynamicsGain;
    bool gateActive, inheritedMute;
    NSInteger inputLeft, inputRight, colorIndex, lowCutSlope, highCutSlope;
    // The preview stores main and alternate input pairs separately.
    NSInteger mainInputRight, altInputLeft, altInputRight, activeInputLeft, activeInputRight;
    bool altSelected, usingAltInput, canSelectInput;
    bool muted, solo, stereo, mono, polarityInverted, lowCut, highCut, delayEnabled, eq, gate, dynamics;
    NSInteger storedColorIndex, iconIndex;
    bool recallSafe, customizationLinked, usesInputColor;
    NSInteger processOrder, tapPoint;
} SCMobileStrip;

typedef struct {
    NSInteger sourceID;
    float gainDb, minimumDb, maximumDb, stepDb;
    bool available;
} SCMobileInputGain;

typedef struct {
    NSInteger sourceKind, sourceID, tap, filter;
    float frequency, q;
} SCMobileSidechain;

typedef struct {
    NSInteger mode;
    float frequency, q, depth;
} SCMobileCrossover;

typedef struct {
    float speakersLeft, speakersRight, phonesLeft, phonesRight;
} SCMobileMonitorPeaks;

typedef struct {
    NSInteger kind, identifier;
} SCMobileTransferTarget;

typedef struct {
    NSInteger mode, kind, identifier, band;
} SCMobileListenState;

typedef struct {
    NSInteger left, right;
    float levelDb;
} SCMobileMonitorPath;

typedef NS_ENUM(NSInteger, SCMobileSendMode) {
    SCMobileSendModeTap,
    SCMobileSendModePost,
    SCMobileSendModeGroup
};

typedef NS_ENUM(NSInteger, SCMobileSendPanLink) {
    SCMobileSendPanLinkIndependent,
    SCMobileSendPanLinkLinked,
    SCMobileSendPanLinkReversed
};

typedef struct {
    bool enabled, pre, isGroup;
    float levelDb, pan;
    SCMobileSendPanLink panLink;
    bool supportsPan, supportsPanLink, supportsIgnoreMute, ignoreMute;
} SCMobileSend;

typedef struct {
    NSInteger kind, index, side;
} SCMobileOutput;

typedef struct {
    NSInteger model, users;
    bool bypassed;
    float mix, leftPeak, rightPeak;
} SCMobileFx;

typedef struct {
    NSInteger slot, mode;
    bool enabled;
    float weightDb, automixAttenuationDb;
} SCMobileInsert;

typedef struct {
    float faderDb;
    bool muted, solo;
} SCMobileGroup;

typedef NS_ENUM(NSInteger, SCMobileConsoleOption) {
    SCMobileConsoleOptionOutputProtection,
    SCMobileConsoleOptionInputSelectOverride,
    SCMobileConsoleOptionDcaMuteGroups,
    SCMobileConsoleOptionMuteOverride,
    SCMobileConsoleOptionStartupMainMute,
    SCMobileConsoleOptionChannelSoloAfterFader,
    SCMobileConsoleOptionBusSoloAfterFader,
    SCMobileConsoleOptionMainSoloAfterFader,
    SCMobileConsoleOptionMatrixSoloAfterFader,
};

typedef struct {
    NSInteger mainLinkMode, outputClipEvents;
    float outputCeilingDb;
    bool globalAlt, inputSelectOverride, dcaMuteGroups, muteOverride, startupMainMute, outputProtection;
    bool channelSoloAfterFader, busSoloAfterFader, mainSoloAfterFader, matrixSoloAfterFader;
} SCMobileConsoleSetup;

@interface SCMobileParameter : NSObject
@property(nonatomic, readonly) NSInteger index, kind, steps;
@property(nonatomic, readonly) float value, minimum, maximum, defaultValue, position;
@property(nonatomic, copy, readonly) NSString *token, *name, *unit, *text;
@property(nonatomic, copy, readonly) NSArray<NSString *> *choices;
@end

@interface SCMobileModel : NSObject
@property(nonatomic, readonly) NSInteger index;
@property(nonatomic, copy, readonly) NSString *token, *name;
@end

@interface SCMobileSceneStrip : NSObject
@property(nonatomic, readonly) NSInteger kind, identifier;
- (instancetype)initWithKind:(NSInteger)kind identifier:(NSInteger)identifier NS_SWIFT_NAME(init(kind:identifier:));
@end

@interface SCMobileSceneScope : NSObject
@property(nonatomic) uint32_t sections, dcas, muteGroups, fxSlots;
@property(nonatomic) BOOL console, allStrips;
@property(nonatomic, copy) NSArray<SCMobileSceneStrip *> *strips;
@end

@interface SCMobileSceneInfo : NSObject
@property(nonatomic, readonly) NSInteger kind, tag, snippetCount;
@property(nonatomic, readonly) BOOL skip, link;
@property(nonatomic, readonly) double fadeSeconds;
@property(nonatomic, copy, readonly) NSString *name, *notes, *origin, *target;
@end

typedef NS_ENUM(NSInteger, SCMobileFaderKind) {
    SCMobileFaderKindEmpty,
    SCMobileFaderKindStrip,
    SCMobileFaderKindDca,
    SCMobileFaderKindSend,
    SCMobileFaderKindSelectedSend,
    SCMobileFaderKindFxParameter,
    SCMobileFaderKindMidi
};

@interface SCMobileFader : NSObject
@property(nonatomic, readonly) SCMobileFaderKind kind;
@property(nonatomic, readonly) NSInteger stripKind, identifier, destinationKind, destinationID;
@property(nonatomic, readonly) BOOL usesDestinationCustomization;
@end

@interface SCMobileLayer : NSObject
@property(nonatomic, copy, readonly) NSString *identifier, *title;
@property(nonatomic, copy, readonly) NSArray<SCMobileFader *> *slots;
@property(nonatomic, readonly) BOOL isUser, hasFactoryOverride;
@end

// Transient screen state. Use on the main thread.
@interface SCMobileMixer : NSObject
- (NSInteger)stripCountForKind:(NSInteger)kind NS_SWIFT_NAME(stripCount(kind:));
- (SCMobileStrip)stripForKind:(NSInteger)kind index:(NSInteger)index NS_SWIFT_NAME(strip(kind:index:));
- (NSString *)stripNameForKind:(NSInteger)kind id:(NSInteger)identifier NS_SWIFT_NAME(stripName(kind:id:));
- (void)setStripName:(NSString *)value kind:(NSInteger)kind id:(NSInteger)identifier NS_SWIFT_NAME(setStripName(_:kind:id:));
- (NSString *)stripTagsForKind:(NSInteger)kind id:(NSInteger)identifier NS_SWIFT_NAME(stripTags(kind:id:));
- (void)setStripTags:(NSString *)value kind:(NSInteger)kind id:(NSInteger)identifier NS_SWIFT_NAME(setStripTags(_:kind:id:));
- (void)setStripColor:(NSInteger)value kind:(NSInteger)kind id:(NSInteger)identifier NS_SWIFT_NAME(setStripColor(_:kind:id:));
- (BOOL)setStripIcon:(NSInteger)value kind:(NSInteger)kind id:(NSInteger)identifier NS_SWIFT_NAME(setStripIcon(_:kind:id:));
- (void)setStripRecallSafe:(BOOL)enabled kind:(NSInteger)kind id:(NSInteger)identifier NS_SWIFT_NAME(setStripRecallSafe(_:kind:id:));
- (void)setStripCustomizationLinked:(BOOL)enabled kind:(NSInteger)kind id:(NSInteger)identifier
    NS_SWIFT_NAME(setStripCustomizationLinked(_:kind:id:));
- (void)setFader:(float)value kind:(NSInteger)kind id:(NSInteger)identifier NS_SWIFT_NAME(setFader(_:kind:id:));
- (void)setMute:(BOOL)value kind:(NSInteger)kind id:(NSInteger)identifier NS_SWIFT_NAME(setMute(_:kind:id:));
- (void)pressMuteForKind:(NSInteger)kind id:(NSInteger)identifier NS_SWIFT_NAME(pressMute(kind:id:));
- (void)setSolo:(BOOL)value kind:(NSInteger)kind id:(NSInteger)identifier NS_SWIFT_NAME(setSolo(_:kind:id:));
- (void)clearSolo NS_SWIFT_NAME(clearSolo());
- (SCMobileListenState)listenState NS_SWIFT_NAME(listenState());
- (BOOL)toggleListenMode:(NSInteger)mode kind:(NSInteger)kind id:(NSInteger)identifier
    NS_SWIFT_NAME(toggleListen(mode:kind:id:));
- (BOOL)toggleListenMode:(NSInteger)mode kind:(NSInteger)kind id:(NSInteger)identifier band:(NSInteger)band
    NS_SWIFT_NAME(toggleListen(mode:kind:id:band:));
- (BOOL)selectListenBand:(NSInteger)band kind:(NSInteger)kind id:(NSInteger)identifier
    NS_SWIFT_NAME(selectListenBand(_:kind:id:));
- (void)stopListening NS_SWIFT_NAME(stopListening());
- (NSInteger)soloMonitorBus NS_SWIFT_NAME(soloMonitorBus());
- (NSInteger)soloMode NS_SWIFT_NAME(soloMode());
- (BOOL)setSoloMode:(NSInteger)mode NS_SWIFT_NAME(setSoloMode(_:));
- (NSInteger)stripSoloBusForKind:(NSInteger)kind id:(NSInteger)identifier NS_SWIFT_NAME(stripSoloBus(kind:id:));
- (BOOL)setStripSoloBus:(NSInteger)bus kind:(NSInteger)kind id:(NSInteger)identifier NS_SWIFT_NAME(setStripSoloBus(_:kind:id:));
- (BOOL)stripSoloSafeForKind:(NSInteger)kind id:(NSInteger)identifier NS_SWIFT_NAME(stripSoloSafe(kind:id:));
- (void)setStripSoloSafe:(BOOL)enabled kind:(NSInteger)kind id:(NSInteger)identifier NS_SWIFT_NAME(setStripSoloSafe(_:kind:id:));
- (BOOL)setSoloMonitorBus:(NSInteger)bus NS_SWIFT_NAME(setSoloMonitorBus(_:));
- (SCMobileMonitorPath)monitorPathAtIndex:(NSInteger)path NS_SWIFT_NAME(monitorPath(_:));
- (BOOL)canSetMonitorOutput:(NSInteger)port path:(NSInteger)path side:(NSInteger)side
    NS_SWIFT_NAME(canSetMonitorOutput(_:path:side:));
- (BOOL)setMonitorOutput:(NSInteger)port path:(NSInteger)path side:(NSInteger)side
    NS_SWIFT_NAME(setMonitorOutput(_:path:side:));
- (void)setMonitorLevel:(float)levelDb path:(NSInteger)path NS_SWIFT_NAME(setMonitorLevel(_:path:));
- (void)setPan:(float)value kind:(NSInteger)kind id:(NSInteger)identifier NS_SWIFT_NAME(setPan(_:kind:id:));
- (void)setWidth:(float)value kind:(NSInteger)kind id:(NSInteger)identifier NS_SWIFT_NAME(setWidth(_:kind:id:));
- (SCMobileInputGain)inputSourceGainForPort:(NSInteger)port NS_SWIFT_NAME(inputSourceGain(port:));
- (NSString *)inputSourceNameForPort:(NSInteger)port NS_SWIFT_NAME(inputSourceName(port:));
- (NSInteger)inputSourceColorForPort:(NSInteger)port NS_SWIFT_NAME(inputSourceColor(port:));
- (void)setInputSourceName:(NSString *)name port:(NSInteger)port NS_SWIFT_NAME(setInputSourceName(_:port:));
- (void)setInputSourceColor:(NSInteger)color port:(NSInteger)port NS_SWIFT_NAME(setInputSourceColor(_:port:));
- (BOOL)copyInputCustomizationAtPort:(NSInteger)port kind:(NSInteger)kind id:(NSInteger)identifier toStrip:(BOOL)toStrip
    NS_SWIFT_NAME(copyInputCustomization(port:kind:id:toStrip:));
- (BOOL)setInputSourceGain:(float)value port:(NSInteger)port NS_SWIFT_NAME(setInputSourceGain(_:port:));
- (void)setTrim:(float)value kind:(NSInteger)kind id:(NSInteger)identifier NS_SWIFT_NAME(setTrim(_:kind:id:));
- (void)setPolarityInverted:(BOOL)value kind:(NSInteger)kind id:(NSInteger)identifier
    NS_SWIFT_NAME(setPolarityInverted(_:kind:id:));
- (void)setBalance:(float)value kind:(NSInteger)kind id:(NSInteger)identifier NS_SWIFT_NAME(setBalance(_:kind:id:));
- (void)setMono:(BOOL)value kind:(NSInteger)kind id:(NSInteger)identifier NS_SWIFT_NAME(setMono(_:kind:id:));
- (void)setInputLeft:(NSInteger)left right:(NSInteger)right kind:(NSInteger)kind id:(NSInteger)identifier
    NS_SWIFT_NAME(setInput(left:right:kind:id:));
- (BOOL)setAltInputLeft:(NSInteger)left right:(NSInteger)right kind:(NSInteger)kind id:(NSInteger)identifier
    NS_SWIFT_NAME(setAltInput(left:right:kind:id:));
- (BOOL)setInputSelectionUsingAlt:(BOOL)alt kind:(NSInteger)kind id:(NSInteger)identifier
    NS_SWIFT_NAME(setInputSelection(usingAlt:kind:id:));
- (void)setLowCutOn:(BOOL)value hz:(float)hz kind:(NSInteger)kind id:(NSInteger)identifier
    NS_SWIFT_NAME(setLowCut(on:hz:kind:id:));
- (void)setLowCutSlope:(NSInteger)value kind:(NSInteger)kind id:(NSInteger)identifier NS_SWIFT_NAME(setLowCutSlope(_:kind:id:));
- (void)setHighCutOn:(BOOL)value hz:(float)hz kind:(NSInteger)kind id:(NSInteger)identifier
    NS_SWIFT_NAME(setHighCut(on:hz:kind:id:));
- (void)setHighCutSlope:(NSInteger)value kind:(NSInteger)kind id:(NSInteger)identifier NS_SWIFT_NAME(setHighCutSlope(_:kind:id:));
- (void)setDelayEnabled:(BOOL)value kind:(NSInteger)kind id:(NSInteger)identifier NS_SWIFT_NAME(setDelayEnabled(_:kind:id:));
- (void)setDelayMilliseconds:(float)value kind:(NSInteger)kind id:(NSInteger)identifier
    NS_SWIFT_NAME(setDelayMilliseconds(_:kind:id:));
- (NSArray<NSString *> *)processingOrders NS_SWIFT_NAME(processingOrders());
- (BOOL)setProcessOrder:(NSInteger)order forChannelID:(NSInteger)identifier NS_SWIFT_NAME(setProcessOrder(_:channelID:));
- (float)tapWidthForChannelID:(NSInteger)identifier NS_SWIFT_NAME(tapWidth(channelID:));
- (BOOL)setTapWidth:(float)width forChannelID:(NSInteger)identifier NS_SWIFT_NAME(setTapWidth(_:channelID:));
- (BOOL)tapEqEnabledForChannelID:(NSInteger)identifier NS_SWIFT_NAME(tapEqEnabled(channelID:));
- (BOOL)setTapEqEnabled:(BOOL)enabled forChannelID:(NSInteger)identifier NS_SWIFT_NAME(setTapEqEnabled(_:channelID:));
- (void)getTapEqBand:(NSInteger)band forChannelID:(NSInteger)identifier
    frequency:(float *)frequency gain:(float *)gain quality:(float *)quality
    NS_SWIFT_NAME(getTapEqBand(_:channelID:frequency:gain:quality:));
- (BOOL)setTapEqBand:(NSInteger)band forChannelID:(NSInteger)identifier
    frequency:(float)frequency gain:(float)gain quality:(float)quality
    NS_SWIFT_NAME(setTapEqBand(_:channelID:frequency:gain:quality:));
- (BOOL)setTapPoint:(NSInteger)tap forChannelID:(NSInteger)identifier NS_SWIFT_NAME(setTapPoint(_:channelID:));
- (NSInteger)transferChannelFromKind:(NSInteger)sourceKind id:(NSInteger)sourceID
    targets:(const SCMobileTransferTarget * _Nullable)targets count:(NSInteger)targetCount scope:(uint32_t)scope
    NS_SWIFT_NAME(transferChannel(fromKind:id:targets:count:scope:));

- (SCMobileSend)sendForKind:(NSInteger)kind id:(NSInteger)identifier bus:(NSInteger)bus NS_SWIFT_NAME(send(kind:id:bus:));
- (void)setSendEnabled:(BOOL)enabled levelDb:(float)levelDb pre:(BOOL)pre kind:(NSInteger)kind id:(NSInteger)identifier bus:(NSInteger)bus
    NS_SWIFT_NAME(setSend(enabled:levelDb:pre:kind:id:bus:));
- (SCMobileSend)sendForKind:(NSInteger)kind id:(NSInteger)identifier destinationKind:(NSInteger)destinationKind destinationID:(NSInteger)destinationID
    NS_SWIFT_NAME(send(kind:id:destinationKind:destinationID:));
- (void)setSendEnabled:(BOOL)enabled levelDb:(float)levelDb pre:(BOOL)pre kind:(NSInteger)kind id:(NSInteger)identifier
    destinationKind:(NSInteger)destinationKind destinationID:(NSInteger)destinationID
    NS_SWIFT_NAME(setSend(enabled:levelDb:pre:kind:id:destinationKind:destinationID:));
- (BOOL)setSendMode:(SCMobileSendMode)mode kind:(NSInteger)kind id:(NSInteger)identifier
    destinationKind:(NSInteger)destinationKind destinationID:(NSInteger)destinationID
    NS_SWIFT_NAME(setSendMode(_:kind:id:destinationKind:destinationID:));
- (BOOL)setSendPan:(float)pan kind:(NSInteger)kind id:(NSInteger)identifier
    destinationKind:(NSInteger)destinationKind destinationID:(NSInteger)destinationID
    NS_SWIFT_NAME(setSendPan(_:kind:id:destinationKind:destinationID:));
- (BOOL)setSendPanLink:(SCMobileSendPanLink)link kind:(NSInteger)kind id:(NSInteger)identifier
    destinationKind:(NSInteger)destinationKind destinationID:(NSInteger)destinationID
    NS_SWIFT_NAME(setSendPanLink(_:kind:id:destinationKind:destinationID:));
- (BOOL)setSendIgnoreMute:(BOOL)enabled kind:(NSInteger)kind id:(NSInteger)identifier
    destinationKind:(NSInteger)destinationKind destinationID:(NSInteger)destinationID
    NS_SWIFT_NAME(setSendIgnoreMute(_:kind:id:destinationKind:destinationID:));

// Processing blocks: gate 0, EQ 1, dynamics 2, filter tool 3.
- (void)setProcessingEnabled:(BOOL)enabled block:(NSInteger)block kind:(NSInteger)kind id:(NSInteger)identifier
    NS_SWIFT_NAME(setProcessingEnabled(_:block:kind:id:));
- (void)setProcessorMix:(float)value block:(NSInteger)block kind:(NSInteger)kind id:(NSInteger)identifier
    NS_SWIFT_NAME(setProcessorMix(_:block:kind:id:));
- (void)setDynamicsGain:(float)value kind:(NSInteger)kind id:(NSInteger)identifier NS_SWIFT_NAME(setDynamicsGain(_:kind:id:));
- (BOOL)readDynamicsCurveForBlock:(NSInteger)block kind:(NSInteger)kind id:(NSInteger)identifier
    inputs:(const float *)inputs outputs:(float *)outputs count:(NSInteger)count
    NS_SWIFT_NAME(readDynamicsCurve(block:kind:id:inputs:outputs:count:));
- (SCMobileSidechain)sidechainForBlock:(NSInteger)block kind:(NSInteger)kind id:(NSInteger)identifier
    NS_SWIFT_NAME(sidechain(block:kind:id:));
- (BOOL)setSidechainSourceKind:(NSInteger)sourceKind sourceID:(NSInteger)sourceID
    block:(NSInteger)block kind:(NSInteger)kind id:(NSInteger)identifier
    NS_SWIFT_NAME(setSidechainSource(kind:id:block:sourceKind:sourceID:));
- (void)setSidechainTap:(NSInteger)tap block:(NSInteger)block kind:(NSInteger)kind id:(NSInteger)identifier
    NS_SWIFT_NAME(setSidechainTap(_:block:kind:id:));
- (void)setSidechainFilter:(NSInteger)filter frequency:(float)frequency q:(float)q
    block:(NSInteger)block kind:(NSInteger)kind id:(NSInteger)identifier
    NS_SWIFT_NAME(setSidechainFilter(_:frequency:q:block:kind:id:));
- (SCMobileCrossover)crossoverForKind:(NSInteger)kind id:(NSInteger)identifier NS_SWIFT_NAME(crossover(kind:id:));
- (void)setCrossoverMode:(NSInteger)mode frequency:(float)frequency q:(float)q depth:(float)depth
    kind:(NSInteger)kind id:(NSInteger)identifier NS_SWIFT_NAME(setCrossover(mode:frequency:q:depth:kind:id:));
- (NSArray<SCMobileParameter *> *)processorParametersForBlock:(NSInteger)block kind:(NSInteger)kind id:(NSInteger)identifier
    NS_SWIFT_NAME(processorParameters(block:kind:id:));
- (void)setProcessorValue:(float)value parameter:(NSInteger)parameter block:(NSInteger)block kind:(NSInteger)kind id:(NSInteger)identifier
    NS_SWIFT_NAME(setProcessorValue(_:parameter:block:kind:id:));
- (void)setProcessorPosition:(float)position parameter:(NSInteger)parameter block:(NSInteger)block kind:(NSInteger)kind id:(NSInteger)identifier
    NS_SWIFT_NAME(setProcessorPosition(_:parameter:block:kind:id:));
- (NSInteger)selectedModelForBlock:(NSInteger)block kind:(NSInteger)kind id:(NSInteger)identifier NS_SWIFT_NAME(selectedModel(block:kind:id:));
- (void)setModel:(NSInteger)model block:(NSInteger)block kind:(NSInteger)kind id:(NSInteger)identifier NS_SWIFT_NAME(setModel(_:block:kind:id:));
- (NSArray<SCMobileModel *> *)modelsForBlock:(NSInteger)block kind:(NSInteger)kind NS_SWIFT_NAME(models(block:kind:));

- (NSInteger)fxSlotCount NS_SWIFT_NAME(fxSlotCount());
- (SCMobileFx)fxSlotAtIndex:(NSInteger)slot NS_SWIFT_NAME(fxSlot(slot:));
- (NSString *)fxSlotNameAtIndex:(NSInteger)slot NS_SWIFT_NAME(fxSlotName(slot:));
- (NSArray<SCMobileModel *> *)fxModelsForSlot:(NSInteger)slot NS_SWIFT_NAME(fxModels(slot:));
- (BOOL)setFxModel:(NSInteger)model slot:(NSInteger)slot NS_SWIFT_NAME(setFxModel(_:slot:));
- (NSArray<NSNumber *> *)fxSlotReservationsForKind:(NSInteger)kind id:(NSInteger)identifier post:(BOOL)post
    NS_SWIFT_NAME(fxSlotReservations(kind:id:post:));
- (NSInteger)insertBuiltInFxModel:(NSInteger)model kind:(NSInteger)kind id:(NSInteger)identifier post:(BOOL)post
    NS_SWIFT_NAME(insertBuiltInFx(_:kind:id:post:));
- (BOOL)assignLoadedFxSlot:(NSInteger)slot kind:(NSInteger)kind id:(NSInteger)identifier post:(BOOL)post
    NS_SWIFT_NAME(assignLoadedFx(_:kind:id:post:));
- (void)setFxBypassed:(BOOL)value slot:(NSInteger)slot NS_SWIFT_NAME(setFxBypassed(_:slot:));
- (void)setFxMix:(float)value slot:(NSInteger)slot NS_SWIFT_NAME(setFxMix(_:slot:));
- (NSArray<SCMobileParameter *> *)fxParametersForSlot:(NSInteger)slot NS_SWIFT_NAME(fxParameters(slot:));
- (void)setFxParameterPosition:(float)position parameter:(NSInteger)parameter slot:(NSInteger)slot
    NS_SWIFT_NAME(setFxParameterPosition(_:parameter:slot:));
- (float)fxTapTempoPeriodAtIndex:(NSInteger)slot NS_SWIFT_NAME(fxTapTempoPeriod(slot:));
- (BOOL)setFxTapTempoInterval:(float)milliseconds slot:(NSInteger)slot NS_SWIFT_NAME(setFxTapTempoInterval(_:slot:));
- (NSInteger)fxTapTempoSlotForInsertPost:(BOOL)post kind:(NSInteger)kind id:(NSInteger)identifier
    NS_SWIFT_NAME(fxTapTempoSlot(post:kind:id:));
- (void)resetFxParametersForSlot:(NSInteger)slot NS_SWIFT_NAME(resetFxParameters(slot:));
- (void)resetFxParameter:(NSInteger)parameter slot:(NSInteger)slot NS_SWIFT_NAME(resetFxParameter(_:slot:));
- (SCMobileInsert)insertPost:(BOOL)post kind:(NSInteger)kind id:(NSInteger)identifier NS_SWIFT_NAME(insert(post:kind:id:));
- (BOOL)applyInsertCustomizationPost:(BOOL)post kind:(NSInteger)kind id:(NSInteger)identifier
    NS_SWIFT_NAME(applyInsertCustomization(post:kind:id:));
- (void)setInsertSlot:(NSInteger)slot enabled:(BOOL)enabled post:(BOOL)post kind:(NSInteger)kind id:(NSInteger)identifier
    NS_SWIFT_NAME(setInsert(slot:enabled:post:kind:id:));
- (BOOL)setPostInsertMode:(NSInteger)mode kind:(NSInteger)kind id:(NSInteger)identifier
    NS_SWIFT_NAME(setPostInsertMode(_:kind:id:));
- (BOOL)setPostInsertEnabled:(BOOL)enabled kind:(NSInteger)kind id:(NSInteger)identifier
    NS_SWIFT_NAME(setPostInsertEnabled(_:kind:id:));
- (BOOL)setAutomixWeight:(float)weight kind:(NSInteger)kind id:(NSInteger)identifier
    NS_SWIFT_NAME(setAutomixWeight(_:kind:id:));
- (BOOL)automixEnabledForGroup:(NSInteger)group NS_SWIFT_NAME(automixEnabled(group:));
- (void)setAutomixEnabled:(BOOL)enabled group:(NSInteger)group NS_SWIFT_NAME(setAutomixEnabled(_:group:));

- (SCMobileConsoleSetup)consoleSetup NS_SWIFT_NAME(consoleSetup());
- (void)setConsoleOption:(SCMobileConsoleOption)option enabled:(BOOL)enabled NS_SWIFT_NAME(setConsoleOption(_:enabled:));
- (void)setMainLinkMode:(NSInteger)mode NS_SWIFT_NAME(setMainLinkMode(_:));
- (void)setOutputCeilingDb:(float)ceiling NS_SWIFT_NAME(setOutputCeilingDb(_:));
- (void)clearOutputClipEvents NS_SWIFT_NAME(clearOutputClipEvents());
- (void)setGlobalInputAlt:(BOOL)alt NS_SWIFT_NAME(setGlobalInputAlt(_:));
- (BOOL)followsGlobalInputForKind:(NSInteger)kind id:(NSInteger)identifier NS_SWIFT_NAME(followsGlobalInput(kind:id:));
- (void)setFollowsGlobalInput:(BOOL)enabled kind:(NSInteger)kind id:(NSInteger)identifier
    NS_SWIFT_NAME(setFollowsGlobalInput(_:kind:id:));
- (BOOL)applyStartupMainMute NS_SWIFT_NAME(applyStartupMainMute());

// Group kind 0 is DCA, 1 is mute group. Group indices start at zero.
- (NSInteger)groupCountForKind:(NSInteger)kind NS_SWIFT_NAME(groupCount(kind:));
- (SCMobileGroup)groupForKind:(NSInteger)kind index:(NSInteger)index NS_SWIFT_NAME(group(kind:index:));
- (NSString *)groupNameForKind:(NSInteger)kind index:(NSInteger)index NS_SWIFT_NAME(groupName(kind:index:));
- (void)setGroupName:(NSString *)value kind:(NSInteger)kind index:(NSInteger)index NS_SWIFT_NAME(setGroupName(_:kind:index:));
- (void)setGroupFader:(float)value kind:(NSInteger)kind index:(NSInteger)index NS_SWIFT_NAME(setGroupFader(_:kind:index:));
- (void)setGroupMute:(BOOL)value kind:(NSInteger)kind index:(NSInteger)index NS_SWIFT_NAME(setGroupMute(_:kind:index:));
- (void)setGroupSolo:(BOOL)value kind:(NSInteger)kind index:(NSInteger)index NS_SWIFT_NAME(setGroupSolo(_:kind:index:));
- (BOOL)isGroupMemberForKind:(NSInteger)kind id:(NSInteger)identifier groupKind:(NSInteger)groupKind groupIndex:(NSInteger)groupIndex
    NS_SWIFT_NAME(isGroupMember(kind:id:groupKind:groupIndex:));
- (void)setGroupMembership:(BOOL)value kind:(NSInteger)kind id:(NSInteger)identifier groupKind:(NSInteger)groupKind groupIndex:(NSInteger)groupIndex
    NS_SWIFT_NAME(setGroupMembership(_:kind:id:groupKind:groupIndex:));

// An output source is off (-1), a physical input (0), or a bus/main/matrix
// (2/3/4). The index is a source number minus one; side 0 is left, 1 is right.
- (SCMobileOutput)outputSourceForPort:(NSInteger)port NS_SWIFT_NAME(outputSource(port:));
- (BOOL)setOutputForPort:(NSInteger)port kind:(NSInteger)kind index:(NSInteger)index side:(NSInteger)side
    NS_SWIFT_NAME(setOutput(port:kind:index:side:));
- (void)muteOutputStrips NS_SWIFT_NAME(muteOutputStrips());

- (NSString *)showName NS_SWIFT_NAME(showName());
- (void)setShowName:(NSString *)name NS_SWIFT_NAME(setShowName(_:));
- (NSArray<SCMobileLayer *> *)surfaceLayersForSection:(NSInteger)section NS_SWIFT_NAME(surfaceLayers(section:));
- (BOOL)toggleSurfaceSpillKind:(NSInteger)kind index:(NSInteger)index sourceKind:(NSInteger)sourceKind sourceID:(NSInteger)sourceID
    NS_SWIFT_NAME(toggleSurfaceSpill(kind:index:sourceKind:sourceID:));
- (void)endSurfaceSpill NS_SWIFT_NAME(endSurfaceSpill());
- (nullable SCMobileLayer *)surfaceSpill NS_SWIFT_NAME(surfaceSpill());
- (NSInteger)surfaceLayerSlotLimit NS_SWIFT_NAME(surfaceLayerSlotLimit());
- (NSString *)surfaceLayerSelectedIDForSection:(NSInteger)section NS_SWIFT_NAME(surfaceLayerSelectedID(section:));
- (NSInteger)surfaceLayerOffsetForSection:(NSInteger)section NS_SWIFT_NAME(surfaceLayerOffset(section:));
- (BOOL)setSurfaceLayerSelection:(NSString *)layerID section:(NSInteger)section offset:(NSInteger)offset
    NS_SWIFT_NAME(setSurfaceLayerSelection(_:section:offset:));
- (BOOL)setSurfaceLayerSlot:(NSInteger)slot section:(NSInteger)section layerID:(NSString *)layerID
                       kind:(SCMobileFaderKind)kind stripKind:(NSInteger)stripKind id:(NSInteger)identifier
    NS_SWIFT_NAME(setSurfaceLayerSlot(_:section:layerID:kind:stripKind:id:));
- (BOOL)setSurfaceLayerSlot:(NSInteger)slot section:(NSInteger)section layerID:(NSString *)layerID
                       kind:(SCMobileFaderKind)kind stripKind:(NSInteger)stripKind id:(NSInteger)identifier
            destinationKind:(NSInteger)destinationKind destinationID:(NSInteger)destinationID
         destinationControls:(BOOL)destinationControls
    NS_SWIFT_NAME(setSurfaceLayerSlot(_:section:layerID:kind:stripKind:id:destinationKind:destinationID:destinationControls:));
- (BOOL)swapSurfaceLayerSlots:(NSString *)layerID section:(NSInteger)section first:(NSInteger)first second:(NSInteger)second
    NS_SWIFT_NAME(swapSurfaceLayerSlots(_:section:first:second:));
- (BOOL)clearSurfaceLayer:(NSString *)layerID section:(NSInteger)section
    NS_SWIFT_NAME(clearSurfaceLayer(_:section:));
- (BOOL)renameSurfaceLayer:(NSString *)layerID section:(NSInteger)section name:(NSString *)name
    NS_SWIFT_NAME(renameSurfaceLayer(_:section:name:));
- (BOOL)restoreSurfaceLayer:(NSString *)layerID section:(NSInteger)section
    NS_SWIFT_NAME(restoreSurfaceLayer(_:section:));
- (NSArray<NSString *> *)sceneNames NS_SWIFT_NAME(sceneNames());
- (nullable SCMobileSceneInfo *)sceneInfoAtIndex:(NSInteger)index NS_SWIFT_NAME(sceneInfo(index:));
- (nullable SCMobileSceneScope *)sceneScopeAtIndex:(NSInteger)index NS_SWIFT_NAME(sceneScope(index:));
- (SCMobileSceneScope *)partialSceneScope NS_SWIFT_NAME(partialSceneScope());
- (BOOL)setSceneScope:(SCMobileSceneScope *)scope index:(NSInteger)index NS_SWIFT_NAME(setSceneScope(_:index:));
- (NSInteger)addScene:(NSString *)name NS_SWIFT_NAME(addScene(_:));
- (NSInteger)addScene:(NSString *)name scope:(nullable SCMobileSceneScope *)scope NS_SWIFT_NAME(addScene(_:scope:));
- (void)updateSceneAtIndex:(NSInteger)index NS_SWIFT_NAME(updateScene(index:));
- (BOOL)updateSceneAtIndex:(NSInteger)index scope:(nullable SCMobileSceneScope *)scope NS_SWIFT_NAME(updateScene(index:scope:));
- (void)deleteSceneAtIndex:(NSInteger)index NS_SWIFT_NAME(deleteScene(index:));
- (BOOL)setSceneMetadataAtIndex:(NSInteger)index name:(NSString *)name notes:(NSString *)notes
                    fadeSeconds:(double)fadeSeconds skip:(BOOL)skip link:(BOOL)link
    NS_SWIFT_NAME(setSceneMetadata(index:name:notes:fadeSeconds:skip:link:));
- (BOOL)moveSceneFrom:(NSInteger)from to:(NSInteger)to NS_SWIFT_NAME(moveScene(from:to:));
- (nullable NSString *)recallSceneAtIndex:(NSInteger)index NS_SWIFT_NAME(recallScene(index:));
- (nullable NSString *)recallSceneAtIndex:(NSInteger)index scope:(SCMobileSceneScope *)scope
                      ignoreGlobalSafes:(BOOL)ignoreSafes NS_SWIFT_NAME(recallScene(index:scope:ignoreGlobalSafes:));
- (nullable NSString *)restoreSceneAtIndex:(NSInteger)index NS_SWIFT_NAME(restoreScene(index:));
// Plot data for the EQ preview. No audio is processed.
- (BOOL)readResponseForKind:(NSInteger)kind id:(NSInteger)identifier block:(NSInteger)block
    frequencies:(const double *)frequencies response:(double *)response count:(NSInteger)count sampleRate:(double)sampleRate
    NS_SWIFT_NAME(readResponse(kind:id:block:frequencies:response:count:sampleRate:));

@end

NS_ASSUME_NONNULL_END

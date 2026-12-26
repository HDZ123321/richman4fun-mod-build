//
// RichManCurrencyMod.m
// 大富翁4Fun Lite (com.softstar.RichmanLite v10.8) 货币修改 & 全解锁插件
//
// 纯 Objective-C Runtime + UIKit 实现，零 CydiaSubstrate / Substitute / ElleKit 依赖，
// 支持 Rootless / Rootful / RootHide 越狱以及 TrollStore 巨魔 / 自签 IPA 直接注入。
//
// 逆向确认的核心类与方法 (RichManLite arm64 v10.8 / 10.8.1):
//   - 商城货币 (GameData 类方法 + NSUserDefaults eIntForKey:/setEInt:forKey:):
//       + (int)ownedCoin / + (void)setOwnedCoin:(int)       // key: @"ownedCoin"
//       + (int)ownedToken / + (void)setOwnedToken:(int)     // key: @"ownedToken"
//   - 局内角色货币 (Char 实例方法):
//       - (long long)money / - (void)setMoney:(long long) / - (void)addMoney:(long long)
//       - (long long)bank  / - (void)setBank:(long long)  / - (void)addBank:(long long)
//       - (int)cardPoint   / - (void)setCardPoint:(int)
//       - (BOOL)isAI       / + (long long)cashMax (0x7fffffff)
//   - 人物 / 皮肤 / 地图 / 载具 / 卡片 / 道具解锁 (GameData + InAppStoreView):
//       地图: GameData +ownedMap / +ownedMap: / +loadOwnedMaps       (UD key: @"ownedMap" + mapId)
//       人物: GameData +ownedChar / +ownedChar: / +loadOwnedChars    (UD key: @"ownedChar" + charId)
//       皮肤: GameData +ownedSuit / +ownedSuit: / +loadOwnedSuits    (UD key: @"ownedSuit" + "%c-%@" (A..G + charId))
//       载具: GameData +ownedVehicle / +ownedVehicle: / +loadOwnedVehicles (UD key: @"ownedVehicle" + id)
//       卡片: GameData +ownedCCard / +ownedCCard: / +loadOwnedCards  (UD key: @"ownedCard" + cardId)
//       道具: GameData +ownedTool / +ownedTool: / +loadOwnedTools    (UD key: @"ownedTool-" + toolId, e.g. DO/DE)
//   - UI 实时刷新:
//       [ViewPlay delegates] -> -updateCharNumberInfoImage / +updateInAppLock
//       [ViewSelect updateInAppLock] / [ViewSelect updateChar] / [ViewSelect updateTicket]
//       [InAppStoreView gate] (labelCoin, labelToken) / [InAppStoreView updateStoreItemsBtn]
//       [ConsumeCardStoreView updateTokens]
//   - 反盗版/完整性检测绕过:
//       iGameRichAppDelegate -checkIsPiracy / -doPiracyAct
//       SecHelper -dbgCheck / -fileCheck1 .. -fileCheck9
//

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>

static NSString * const kRMModLockCurrencyKey = @"com.rmmod.lock_currency_no_decrease";
static NSString * const kRMModUnlockAllKey    = @"com.rmmod.force_unlock_all";
static const long long kRMCashSafeMax = 2147483647LL; // 与 [Char cashMax] 一致

static BOOL gLockNoDecrease = NO;
static BOOL gForceUnlockAll = NO;
static BOOL gBypassLockGuard = NO;

#pragma mark - 原始 IMP 保存

static void (*orig_setOwnedCoin)(id, SEL, int) = NULL;
static void (*orig_setOwnedToken)(id, SEL, int) = NULL;
static void (*orig_char_setMoney)(id, SEL, long long) = NULL;
static void (*orig_char_setBank)(id, SEL, long long) = NULL;
static void (*orig_char_setCardPoint)(id, SEL, int) = NULL;
static void (*orig_char_addMoney)(id, SEL, long long) = NULL;
static void (*orig_char_addBank)(id, SEL, long long) = NULL;

static id (*orig_xibname)(id, SEL) = NULL;
static BOOL (*orig_didFinishLaunching)(id, SEL, id, id) = NULL;
static void (*orig_rvc_viewDidLoad)(id, SEL) = NULL;
static void (*orig_viewBase_viewDidLoad)(id, SEL) = NULL;
static void (*orig_littleGame_viewDidLoad)(id, SEL) = NULL;

static int (*orig_ownedMap_arg)(id, SEL, int) = NULL;
static int (*orig_ownedChar_arg)(id, SEL, int) = NULL;
static int (*orig_ownedSuit_arg)(id, SEL, id) = NULL;
static int (*orig_ownedCCard_arg)(id, SEL, int) = NULL;
static int (*orig_ownedVehicle_arg)(id, SEL, int) = NULL;
static int (*orig_ownedTool_arg)(id, SEL, id) = NULL;

#pragma mark - 类型安全 objc_msgSend 封装

static inline id rm_call_id(id target, SEL sel) {
    if (!target || ![target respondsToSelector:sel]) return nil;
    return ((id (*)(id, SEL))objc_msgSend)(target, sel);
}

static inline id rm_call_id_int(id target, SEL sel, int arg) {
    if (!target || ![target respondsToSelector:sel]) return nil;
    return ((id (*)(id, SEL, int))objc_msgSend)(target, sel, arg);
}

static inline void rm_call_void(id target, SEL sel) {
    if (!target || ![target respondsToSelector:sel]) return;
    ((void (*)(id, SEL))objc_msgSend)(target, sel);
}

static inline int rm_call_int(id target, SEL sel) {
    if (!target || ![target respondsToSelector:sel]) return 0;
    return ((int (*)(id, SEL))objc_msgSend)(target, sel);
}

static inline BOOL rm_call_bool(id target, SEL sel) {
    if (!target || ![target respondsToSelector:sel]) return NO;
    return ((BOOL (*)(id, SEL))objc_msgSend)(target, sel);
}

static inline long long rm_call_ll(id target, SEL sel) {
    if (!target || ![target respondsToSelector:sel]) return 0;
    return ((long long (*)(id, SEL))objc_msgSend)(target, sel);
}

static inline void rm_call_void_int(id target, SEL sel, int arg) {
    if (!target || ![target respondsToSelector:sel]) return;
    ((void (*)(id, SEL, int))objc_msgSend)(target, sel, arg);
}

static inline void rm_call_void_ll(id target, SEL sel, long long arg) {
    if (!target || ![target respondsToSelector:sel]) return;
    ((void (*)(id, SEL, long long))objc_msgSend)(target, sel, arg);
}

static inline int rm_defaults_eInt(NSString *key) {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    SEL sel = NSSelectorFromString(@"eIntForKey:");
    if ([ud respondsToSelector:sel]) {
        return ((int (*)(id, SEL, id))objc_msgSend)(ud, sel, key);
    }
    return (int)[ud integerForKey:key];
}

static inline void rm_defaults_setEInt(int val, NSString *key) {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    SEL sel = NSSelectorFromString(@"setEInt:forKey:");
    if ([ud respondsToSelector:sel]) {
        ((void (*)(id, SEL, int, id))objc_msgSend)(ud, sel, val, key);
    } else {
        [ud setInteger:val forKey:key];
    }
}

static inline void rm_defaults_sync(void) {
    [[NSUserDefaults standardUserDefaults] synchronize];
}

#pragma mark - 通用 Method Swizzle 助手

static BOOL rm_replace_method(Class cls, SEL sel, IMP newImp, IMP *outOrig) {
    if (!cls || !sel || !newImp) return NO;
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return NO;
    IMP oldImp = method_setImplementation(m, newImp);
    if (outOrig) *outOrig = oldImp;
    return oldImp != NULL;
}

#pragma mark - 货币读写与 UI 刷新核心接口

static int rm_get_owned_coin(void) {
    Class gameDataCls = objc_getClass("GameData");
    int memVal = rm_call_int((id)gameDataCls, NSSelectorFromString(@"ownedCoin"));
    if (memVal == 0) {
        int saved = rm_defaults_eInt(@"ownedCoin");
        if (saved > 0) return saved;
    }
    return memVal;
}

static int rm_get_owned_token(void) {
    Class gameDataCls = objc_getClass("GameData");
    int memVal = rm_call_int((id)gameDataCls, NSSelectorFromString(@"ownedToken"));
    if (memVal == 0) {
        int saved = rm_defaults_eInt(@"ownedToken");
        if (saved > 0) return saved;
    }
    return memVal;
}

static void rm_refresh_store_ui(int coin, int token) {
    Class storeCls = objc_getClass("InAppStoreView");
    id storeView = rm_call_id((id)storeCls, NSSelectorFromString(@"gate"));
    if (storeView) {
        Ivar ivCoin = class_getInstanceVariable(storeCls, "labelCoin");
        if (ivCoin) {
            id lbl = object_getIvar(storeView, ivCoin);
            if ([lbl isKindOfClass:[UILabel class]]) {
                [(UILabel *)lbl setText:[NSString stringWithFormat:@"%d", coin]];
            }
        }
        Ivar ivToken = class_getInstanceVariable(storeCls, "labelToken");
        if (ivToken) {
            id lbl = object_getIvar(storeView, ivToken);
            if ([lbl isKindOfClass:[UILabel class]]) {
                [(UILabel *)lbl setText:[NSString stringWithFormat:@"%d", token]];
            }
        }
    }
    Class ccStoreCls = objc_getClass("ConsumeCardStoreView");
    rm_call_void((id)ccStoreCls, NSSelectorFromString(@"updateTokens"));
}

static void rm_set_owned_coin(int val) {
    if (val < 0) val = 0;
    if (val > 999999999) val = 999999999;
    Class gameDataCls = objc_getClass("GameData");
    gBypassLockGuard = YES;
    rm_call_void_int((id)gameDataCls, NSSelectorFromString(@"setOwnedCoin:"), val);
    gBypassLockGuard = NO;
    rm_defaults_setEInt(val, @"ownedCoin");
    rm_defaults_sync();
    rm_refresh_store_ui(val, rm_get_owned_token());
}

static void rm_set_owned_token(int val) {
    if (val < 0) val = 0;
    if (val > 999999999) val = 999999999;
    Class gameDataCls = objc_getClass("GameData");
    gBypassLockGuard = YES;
    rm_call_void_int((id)gameDataCls, NSSelectorFromString(@"setOwnedToken:"), val);
    gBypassLockGuard = NO;
    rm_defaults_setEInt(val, @"ownedToken");
    rm_defaults_sync();
    rm_refresh_store_ui(rm_get_owned_coin(), val);
}

static id rm_get_view_play(void) {
    Class vpCls = objc_getClass("ViewPlay");
    if (!vpCls) return nil;
    return rm_call_id((id)vpCls, NSSelectorFromString(@"delegates"));
}

static NSArray<id> *rm_get_human_chars(void) {
    id vp = rm_get_view_play();
    if (!vp) return @[];

    NSMutableArray *humans = [NSMutableArray array];
    int total = 0;
    Class rvcCls = objc_getClass("RootViewController");
    id rvc = rm_call_id((id)rvcCls, NSSelectorFromString(@"shareDelegate"));
    id gamedata = rm_call_id(rvc, NSSelectorFromString(@"gamedata"));
    if (gamedata) {
        total = rm_call_int(gamedata, NSSelectorFromString(@"totalPlayers"));
    }
    if (total <= 0 || total > 10) total = 4;

    SEL getCharSel = NSSelectorFromString(@"getChar:");
    SEL isAISel = NSSelectorFromString(@"isAI");
    for (int i = 0; i < total; i++) {
        id ch = rm_call_id_int(vp, getCharSel, i);
        if (ch && !rm_call_bool(ch, isAISel)) {
            [humans addObject:ch];
        }
    }

    if (humans.count == 0) {
        id curr = rm_call_id(vp, NSSelectorFromString(@"getCurrChar"));
        if (curr) [humans addObject:curr];
    }
    return humans;
}

static id rm_get_primary_char(void) {
    return rm_get_human_chars().firstObject;
}

static void rm_refresh_ingame_ui(void) {
    id vp = rm_get_view_play();
    if (vp) {
        rm_call_void(vp, NSSelectorFromString(@"updateCharNumberInfoImage"));
    }
}

static void rm_apply_ingame_currency(long long money, long long bank, int cardPoint,
                                     BOOL setMoney, BOOL setBank, BOOL setPoint) {
    NSArray *chars = rm_get_human_chars();
    if (chars.count == 0) return;

    if (money < 0) money = 0;
    if (money > kRMCashSafeMax) money = kRMCashSafeMax;
    if (bank < 0) bank = 0;
    if (bank > kRMCashSafeMax) bank = kRMCashSafeMax;
    if (cardPoint < 0) cardPoint = 0;
    if (cardPoint > 999999) cardPoint = 999999;

    gBypassLockGuard = YES;
    for (id ch in chars) {
        if (setMoney) rm_call_void_ll(ch, NSSelectorFromString(@"setMoney:"), money);
        if (setBank)  rm_call_void_ll(ch, NSSelectorFromString(@"setBank:"), bank);
        if (setPoint) rm_call_void_int(ch, NSSelectorFromString(@"setCardPoint:"), cardPoint);
    }
    gBypassLockGuard = NO;

    rm_refresh_ingame_ui();
}

#pragma mark - 一键全解锁（人物 / 皮肤 / 地图 / 载具 / 卡片 / 道具）

static void rm_collect_strings_from_selector(Class cls, NSString *selName, NSMutableSet<NSString *> *bag) {
    if (!cls || !selName || !bag) return;
    id arr = rm_call_id((id)cls, NSSelectorFromString(selName));
    if (![arr isKindOfClass:[NSArray class]]) return;
    for (id item in (NSArray *)arr) {
        if ([item isKindOfClass:[NSString class]]) {
            [bag addObject:(NSString *)item];
        } else if ([item respondsToSelector:@selector(stringValue)]) {
            [bag addObject:[item stringValue]];
        }
    }
}

static NSMutableDictionary *rm_ensure_dict(Class gameDataCls, NSString *getterName, NSString *setterName) {
    id d = rm_call_id((id)gameDataCls, NSSelectorFromString(getterName));
    if ([d isKindOfClass:[NSMutableDictionary class]]) {
        return (NSMutableDictionary *)d;
    }
    NSMutableDictionary *md = [d isKindOfClass:[NSDictionary class]]
        ? [NSMutableDictionary dictionaryWithDictionary:(NSDictionary *)d]
        : [NSMutableDictionary dictionary];
    SEL setSel = NSSelectorFromString(setterName);
    if ([(id)gameDataCls respondsToSelector:setSel]) {
        ((void (*)(id, SEL, id))objc_msgSend)((id)gameDataCls, setSel, md);
    }
    return md;
}

static NSString *rm_unlock_everything(void) {
    Class gameDataCls = objc_getClass("GameData");
    Class storeCls    = objc_getClass("InAppStoreView");
    if (!gameDataCls || !storeCls) {
        return @"未找到 GameData/InAppStoreView 类";
    }

    // 1. 收集所有地图 ID
    NSMutableSet<NSString *> *mapIds = [NSMutableSet set];
    rm_collect_strings_from_selector(storeCls, @"getMapsForSale", mapIds);
    rm_collect_strings_from_selector(storeCls, @"getMapsForPlay", mapIds);
    rm_collect_strings_from_selector(storeCls, @"getMapsForTokenSale", mapIds);

    NSMutableDictionary *mapDict = rm_ensure_dict(gameDataCls, @"ownedMap", @"setOwnedMap:");
    for (NSString *mid in mapIds) {
        rm_defaults_setEInt(1, [@"ownedMap" stringByAppendingString:mid]);
        mapDict[mid] = @"1";
    }

    // 2. 收集所有人物 ID（包含售卖人物、可选人物、隐藏人物、展示人物）
    NSMutableSet<NSString *> *charIds = [NSMutableSet set];
    rm_collect_strings_from_selector(storeCls, @"getCharsForSale", charIds);
    rm_collect_strings_from_selector(storeCls, @"getCharsForPlay", charIds);
    rm_collect_strings_from_selector(storeCls, @"getCharsForPlayHide", charIds);
    rm_collect_strings_from_selector(storeCls, @"getCharsForShowPlay", charIds);
    rm_collect_strings_from_selector(storeCls, @"getCharsForTokenSale", charIds);
    rm_collect_strings_from_selector(storeCls, @"getCharsForCoinSale", charIds);
    rm_collect_strings_from_selector(storeCls, @"getCharsForSuitSale", charIds);

    NSMutableDictionary *charDict = rm_ensure_dict(gameDataCls, @"ownedChar", @"setOwnedChar:");
    for (NSString *cid in charIds) {
        rm_defaults_setEInt(1, [@"ownedChar" stringByAppendingString:cid]);
        charDict[cid] = @"1";
    }

    // 3. 收集所有人物皮肤/套装 (key 格式由 loadOwnedSuits 反汇编确认: "%c-%@", suitIdx + 'A', charId)
    NSMutableSet<NSString *> *suitIdxSet = [NSMutableSet set];
    rm_collect_strings_from_selector(storeCls, @"getSuitForPlay", suitIdxSet);
    if (suitIdxSet.count == 0) {
        for (int s = 0; s < 7; s++) {
            [suitIdxSet addObject:[NSString stringWithFormat:@"%d", s]];
        }
    }

    NSMutableDictionary *suitDict = rm_ensure_dict(gameDataCls, @"ownedSuit", @"setOwnedSuit:");
    NSUInteger suitCount = 0;
    for (NSString *cid in charIds) {
        for (NSString *sStr in suitIdxSet) {
            int letter = [sStr intValue] + 'A';
            NSString *suitKey = [NSString stringWithFormat:@"%c-%@", (char)letter, cid];
            rm_defaults_setEInt(1, [@"ownedSuit" stringByAppendingString:suitKey]);
            suitDict[suitKey] = @"1";
            suitCount++;
        }
    }

    // 4. 所有专属交通工具/载具 (UD key: @"ownedVehicle" + id)
    NSMutableSet<NSString *> *vehIds = [NSMutableSet setWithSet:charIds];
    rm_collect_strings_from_selector(storeCls, @"getVehicleForShowPlay", vehIds);
    NSMutableDictionary *vehDict = rm_ensure_dict(gameDataCls, @"ownedVehicle", @"setOwnedVehicle:");
    for (NSString *vid in vehIds) {
        rm_defaults_setEInt(1, [@"ownedVehicle" stringByAppendingString:vid]);
        vehDict[vid] = @"1";
    }

    // 5. 所有商城卡片 (UD key: @"ownedCard" + cardId)
    NSMutableSet<NSString *> *cardIds = [NSMutableSet set];
    rm_collect_strings_from_selector(storeCls, @"getCardsForSale", cardIds);
    rm_collect_strings_from_selector(storeCls, @"getCardsForDefault1", cardIds);
    NSMutableDictionary *cardDict = rm_ensure_dict(gameDataCls, @"ownedCCard", @"setOwnedCCard:");
    for (NSString *kid in cardIds) {
        rm_defaults_setEInt(1, [@"ownedCard" stringByAppendingString:kid]);
        cardDict[kid] = @"1";
    }

    // 6. 所有商城道具/特殊骰子 (UD key: @"ownedTool-" + toolId, 如 DO / DE)
    NSMutableSet<NSString *> *toolIds = [NSMutableSet set];
    rm_collect_strings_from_selector(storeCls, @"getStoreTools", toolIds);
    [toolIds addObject:@"DO"];
    [toolIds addObject:@"DE"];
    NSMutableDictionary *toolDict = rm_ensure_dict(gameDataCls, @"ownedTool", @"setOwnedTool:");
    for (NSString *tid in toolIds) {
        rm_defaults_setEInt(1, [@"ownedTool-" stringByAppendingString:tid]);
        toolDict[tid] = @"1";
    }

    rm_defaults_sync();

    // 重新走一遍游戏原生加载逻辑，确保全部缓存结构一致
    rm_call_void((id)gameDataCls, NSSelectorFromString(@"loadOwnedMaps"));
    rm_call_void((id)gameDataCls, NSSelectorFromString(@"loadOwnedChars"));
    rm_call_void((id)gameDataCls, NSSelectorFromString(@"loadOwnedSuits"));
    rm_call_void((id)gameDataCls, NSSelectorFromString(@"loadOwnedVehicles"));
    rm_call_void((id)gameDataCls, NSSelectorFromString(@"loadOwnedCards"));
    rm_call_void((id)gameDataCls, NSSelectorFromString(@"loadOwnedTools"));

    // 再次确保内存字典涵盖隐藏人物与全皮肤
    NSMutableDictionary *reMap  = rm_ensure_dict(gameDataCls, @"ownedMap", @"setOwnedMap:");
    NSMutableDictionary *reChar = rm_ensure_dict(gameDataCls, @"ownedChar", @"setOwnedChar:");
    NSMutableDictionary *reSuit = rm_ensure_dict(gameDataCls, @"ownedSuit", @"setOwnedSuit:");
    NSMutableDictionary *reVeh  = rm_ensure_dict(gameDataCls, @"ownedVehicle", @"setOwnedVehicle:");
    NSMutableDictionary *reCard = rm_ensure_dict(gameDataCls, @"ownedCCard", @"setOwnedCCard:");
    NSMutableDictionary *reTool = rm_ensure_dict(gameDataCls, @"ownedTool", @"setOwnedTool:");
    for (NSString *k in mapIds)  reMap[k]  = @"1";
    for (NSString *k in charIds) reChar[k] = @"1";
    for (NSString *k in vehIds)  reVeh[k]  = @"1";
    for (NSString *k in cardIds) reCard[k] = @"1";
    for (NSString *k in toolIds) reTool[k] = @"1";
    for (NSString *cid in charIds) {
        for (NSString *sStr in suitIdxSet) {
            NSString *suitKey = [NSString stringWithFormat:@"%c-%@", (char)([sStr intValue] + 'A'), cid];
            reSuit[suitKey] = @"1";
        }
    }

    // 自动启用常驻全解锁 Hook 并持久化，防止云同步把本地字典刷回未解锁
    gForceUnlockAll = YES;
    [[NSUserDefaults standardUserDefaults] setBool:YES forKey:kRMModUnlockAllKey];
    rm_defaults_sync();

    // 实时刷新选人/选地图/商城/图鉴界面
    Class vsCls = objc_getClass("ViewSelect");
    rm_call_void((id)vsCls, NSSelectorFromString(@"updateInAppLock"));
    rm_call_void((id)vsCls, NSSelectorFromString(@"updateChar"));
    rm_call_void((id)vsCls, NSSelectorFromString(@"updateTicket"));

    Class vpCls = objc_getClass("ViewPlay");
    rm_call_void((id)vpCls, NSSelectorFromString(@"updateInAppLock"));

    rm_call_void((id)storeCls, NSSelectorFromString(@"updateStoreItemsBtn"));

    return [NSString stringWithFormat:@"全解锁完成：%lu地图 / %lu人物 / %lu皮肤 / %lu载具 / %lu卡片 / %lu道具",
            (unsigned long)mapIds.count,
            (unsigned long)charIds.count,
            (unsigned long)suitCount,
            (unsigned long)vehIds.count,
            (unsigned long)cardIds.count,
            (unsigned long)toolIds.count];
}

#pragma mark - 消费不减 & 强制全解锁 Hook 实现

static void hooked_setOwnedCoin(id self, SEL _cmd, int val) {
    if (gLockNoDecrease && !gBypassLockGuard) {
        int cur = rm_call_int(self, NSSelectorFromString(@"ownedCoin"));
        if (val < cur) return;
    }
    if (orig_setOwnedCoin) orig_setOwnedCoin(self, _cmd, val);
}

static void hooked_setOwnedToken(id self, SEL _cmd, int val) {
    if (gLockNoDecrease && !gBypassLockGuard) {
        int cur = rm_call_int(self, NSSelectorFromString(@"ownedToken"));
        if (val < cur) return;
    }
    if (orig_setOwnedToken) orig_setOwnedToken(self, _cmd, val);
}

static void hooked_char_setMoney(id self, SEL _cmd, long long val) {
    if (gLockNoDecrease && !gBypassLockGuard && !rm_call_bool(self, NSSelectorFromString(@"isAI"))) {
        long long cur = rm_call_ll(self, NSSelectorFromString(@"money"));
        if (val < cur) return;
    }
    if (orig_char_setMoney) orig_char_setMoney(self, _cmd, val);
}

static void hooked_char_setBank(id self, SEL _cmd, long long val) {
    if (gLockNoDecrease && !gBypassLockGuard && !rm_call_bool(self, NSSelectorFromString(@"isAI"))) {
        long long cur = rm_call_ll(self, NSSelectorFromString(@"bank"));
        if (val < cur) return;
    }
    if (orig_char_setBank) orig_char_setBank(self, _cmd, val);
}

static void hooked_char_setCardPoint(id self, SEL _cmd, int val) {
    if (gLockNoDecrease && !gBypassLockGuard && !rm_call_bool(self, NSSelectorFromString(@"isAI"))) {
        int cur = rm_call_int(self, NSSelectorFromString(@"cardPoint"));
        if (val < cur) return;
    }
    if (orig_char_setCardPoint) orig_char_setCardPoint(self, _cmd, val);
}

static void hooked_char_addMoney(id self, SEL _cmd, long long delta) {
    if (gLockNoDecrease && !gBypassLockGuard && delta < 0 && !rm_call_bool(self, NSSelectorFromString(@"isAI"))) {
        return;
    }
    if (orig_char_addMoney) orig_char_addMoney(self, _cmd, delta);
}

static void hooked_char_addBank(id self, SEL _cmd, long long delta) {
    if (gLockNoDecrease && !gBypassLockGuard && delta < 0 && !rm_call_bool(self, NSSelectorFromString(@"isAI"))) {
        return;
    }
    if (orig_char_addBank) orig_char_addBank(self, _cmd, delta);
}

static int hooked_ownedMap_arg(id self, SEL _cmd, int mapId) {
    if (gForceUnlockAll) return 1;
    return orig_ownedMap_arg ? orig_ownedMap_arg(self, _cmd, mapId) : 0;
}

static int hooked_ownedChar_arg(id self, SEL _cmd, int charId) {
    if (gForceUnlockAll) return 1;
    return orig_ownedChar_arg ? orig_ownedChar_arg(self, _cmd, charId) : 0;
}

static int hooked_ownedSuit_arg(id self, SEL _cmd, id suitKey) {
    if (gForceUnlockAll) return 1;
    return orig_ownedSuit_arg ? orig_ownedSuit_arg(self, _cmd, suitKey) : 0;
}

static int hooked_ownedCCard_arg(id self, SEL _cmd, int cardId) {
    if (gForceUnlockAll) return 1;
    return orig_ownedCCard_arg ? orig_ownedCCard_arg(self, _cmd, cardId) : 0;
}

static int hooked_ownedVehicle_arg(id self, SEL _cmd, int vehId) {
    if (gForceUnlockAll) return 1;
    return orig_ownedVehicle_arg ? orig_ownedVehicle_arg(self, _cmd, vehId) : 0;
}

static int hooked_ownedTool_arg(id self, SEL _cmd, id toolKey) {
    if (gForceUnlockAll) return 1;
    return orig_ownedTool_arg ? orig_ownedTool_arg(self, _cmd, toolKey) : 0;
}

#pragma mark - iPad 全面屏适配与状态栏隐藏 Hook

static CGRect rm_landscape_screen_bounds(void) {
    CGRect b = [UIScreen mainScreen].bounds;
    CGFloat w = MAX(b.size.width, b.size.height);
    CGFloat h = MIN(b.size.width, b.size.height);
    return CGRectMake(0, 0, w, h);
}

static id hooked_xibname(id self, SEL _cmd) {
    NSString *name = orig_xibname ? (NSString *)orig_xibname(self, _cmd) : nil;
    if ([name isKindOfClass:[NSString class]] && name.length > 0) {
        if ([[NSBundle mainBundle] pathForResource:name ofType:@"nib"] != nil) {
            return name;
        }
    }
    // 若未来机型返回了包内未收录的 View_iPad_XXXX，自动回退到存在的 View_iPad 防止崩溃
    if ([UIDevice currentDevice].userInterfaceIdiom == UIUserInterfaceIdiomPad) {
        if ([[NSBundle mainBundle] pathForResource:@"View_iPad" ofType:@"nib"] != nil) {
            return @"View_iPad";
        }
    }
    return name ?: @"View";
}

static BOOL hooked_didFinishLaunching(id self, SEL _cmd, id application, id launchOptions) {
    CGRect fullBounds = rm_landscape_screen_bounds();
    UIWindow *win = rm_call_id(self, NSSelectorFromString(@"window"));
    if ([win isKindOfClass:[UIWindow class]]) {
        win.frame = fullBounds;
    }
    BOOL ret = orig_didFinishLaunching ? orig_didFinishLaunching(self, _cmd, application, launchOptions) : YES;
    win = rm_call_id(self, NSSelectorFromString(@"window"));
    if ([win isKindOfClass:[UIWindow class]]) {
        win.frame = fullBounds;
        win.backgroundColor = [UIColor blackColor];
        UIViewController *rvc = win.rootViewController;
        if (rvc && rvc.view) {
            rvc.view.frame = win.bounds;
            rvc.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        }
    }
    return ret;
}

static void rm_fit_vc_view_to_fullscreen(id vc) {
    if (![vc isKindOfClass:[UIViewController class]]) return;
    UIView *v = [(UIViewController *)vc view];
    if (!v) return;
    CGRect fullBounds = rm_landscape_screen_bounds();
    v.frame = fullBounds;
    v.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
}

static void hooked_rvc_viewDidLoad(id self, SEL _cmd) {
    rm_fit_vc_view_to_fullscreen(self);
    if (orig_rvc_viewDidLoad) orig_rvc_viewDidLoad(self, _cmd);
    rm_fit_vc_view_to_fullscreen(self);
}

static void hooked_viewBase_viewDidLoad(id self, SEL _cmd) {
    rm_fit_vc_view_to_fullscreen(self);
    if (orig_viewBase_viewDidLoad) orig_viewBase_viewDidLoad(self, _cmd);
}

static void hooked_littleGame_viewDidLoad(id self, SEL _cmd) {
    rm_fit_vc_view_to_fullscreen(self);
    if (orig_littleGame_viewDidLoad) orig_littleGame_viewDidLoad(self, _cmd);
}

static BOOL hooked_return_yes(id self, SEL _cmd) {
    (void)self; (void)_cmd;
    return YES;
}

static void rm_add_or_replace_bool_method(Class cls, SEL sel, IMP imp) {
    if (!cls || !sel || !imp) return;
    if (!class_addMethod(cls, sel, imp, "B16@0:8")) {
        rm_replace_method(cls, sel, imp, NULL);
    }
}

#pragma mark - 反盗版/重签检测绕过

static void hooked_noop_void(id self, SEL _cmd) {
    (void)self; (void)_cmd;
}

static BOOL hooked_return_no(id self, SEL _cmd) {
    (void)self; (void)_cmd;
    return NO;
}

static void rm_install_hooks(void) {
    // 1. 绕过反盗版/完整性检测 + iPad 全屏适配与防缺失 NIB 崩溃兜底
    Class appDelCls = objc_getClass("iGameRichAppDelegate");
    if (appDelCls) {
        rm_replace_method(appDelCls, NSSelectorFromString(@"checkIsPiracy"), (IMP)hooked_noop_void, NULL);
        rm_replace_method(appDelCls, NSSelectorFromString(@"doPiracyAct"), (IMP)hooked_noop_void, NULL);
        rm_replace_method(object_getClass(appDelCls), NSSelectorFromString(@"xibname"), (IMP)hooked_xibname, (IMP *)&orig_xibname);
        rm_replace_method(appDelCls, NSSelectorFromString(@"application:didFinishLaunchingWithOptions:"), (IMP)hooked_didFinishLaunching, (IMP *)&orig_didFinishLaunching);
    }
    Class rvcCls = objc_getClass("RootViewController");
    if (rvcCls) {
        rm_replace_method(rvcCls, NSSelectorFromString(@"viewDidLoad"), (IMP)hooked_rvc_viewDidLoad, (IMP *)&orig_rvc_viewDidLoad);
        rm_add_or_replace_bool_method(rvcCls, NSSelectorFromString(@"prefersStatusBarHidden"), (IMP)hooked_return_yes);
        rm_add_or_replace_bool_method(rvcCls, NSSelectorFromString(@"prefersHomeIndicatorAutoHidden"), (IMP)hooked_return_yes);
    }
    Class viewBaseCls = objc_getClass("ViewBase");
    if (viewBaseCls) {
        rm_replace_method(viewBaseCls, NSSelectorFromString(@"viewDidLoad"), (IMP)hooked_viewBase_viewDidLoad, (IMP *)&orig_viewBase_viewDidLoad);
        rm_add_or_replace_bool_method(viewBaseCls, NSSelectorFromString(@"prefersStatusBarHidden"), (IMP)hooked_return_yes);
        rm_add_or_replace_bool_method(viewBaseCls, NSSelectorFromString(@"prefersHomeIndicatorAutoHidden"), (IMP)hooked_return_yes);
    }
    Class littleGameCls = objc_getClass("LittleGameBase");
    if (littleGameCls) {
        rm_replace_method(littleGameCls, NSSelectorFromString(@"viewDidLoad"), (IMP)hooked_littleGame_viewDidLoad, (IMP *)&orig_littleGame_viewDidLoad);
    }
    Class secCls = objc_getClass("SecHelper");
    if (secCls) {
        rm_replace_method(secCls, NSSelectorFromString(@"dbgCheck"), (IMP)hooked_return_no, NULL);
        for (int i = 1; i <= 9; i++) {
            NSString *selName = [NSString stringWithFormat:@"fileCheck%d", i];
            rm_replace_method(secCls, NSSelectorFromString(selName), (IMP)hooked_return_no, NULL);
        }
    }

    // 2. GameData 类方法（在 metaclass 上）
    Class gameDataCls = objc_getClass("GameData");
    if (gameDataCls) {
        Class meta = object_getClass(gameDataCls);
        rm_replace_method(meta, NSSelectorFromString(@"setOwnedCoin:"), (IMP)hooked_setOwnedCoin, (IMP *)&orig_setOwnedCoin);
        rm_replace_method(meta, NSSelectorFromString(@"setOwnedToken:"), (IMP)hooked_setOwnedToken, (IMP *)&orig_setOwnedToken);
        rm_replace_method(meta, NSSelectorFromString(@"ownedMap:"), (IMP)hooked_ownedMap_arg, (IMP *)&orig_ownedMap_arg);
        rm_replace_method(meta, NSSelectorFromString(@"ownedChar:"), (IMP)hooked_ownedChar_arg, (IMP *)&orig_ownedChar_arg);
        rm_replace_method(meta, NSSelectorFromString(@"ownedSuit:"), (IMP)hooked_ownedSuit_arg, (IMP *)&orig_ownedSuit_arg);
        rm_replace_method(meta, NSSelectorFromString(@"ownedCCard:"), (IMP)hooked_ownedCCard_arg, (IMP *)&orig_ownedCCard_arg);
        rm_replace_method(meta, NSSelectorFromString(@"ownedVehicle:"), (IMP)hooked_ownedVehicle_arg, (IMP *)&orig_ownedVehicle_arg);
        rm_replace_method(meta, NSSelectorFromString(@"ownedTool:"), (IMP)hooked_ownedTool_arg, (IMP *)&orig_ownedTool_arg);
    }

    // 3. Char 局内货币实例方法
    Class charCls = objc_getClass("Char");
    if (charCls) {
        rm_replace_method(charCls, NSSelectorFromString(@"setMoney:"), (IMP)hooked_char_setMoney, (IMP *)&orig_char_setMoney);
        rm_replace_method(charCls, NSSelectorFromString(@"setBank:"), (IMP)hooked_char_setBank, (IMP *)&orig_char_setBank);
        rm_replace_method(charCls, NSSelectorFromString(@"setCardPoint:"), (IMP)hooked_char_setCardPoint, (IMP *)&orig_char_setCardPoint);
        rm_replace_method(charCls, NSSelectorFromString(@"addMoney:"), (IMP)hooked_char_addMoney, (IMP *)&orig_char_addMoney);
        rm_replace_method(charCls, NSSelectorFromString(@"addBank:"), (IMP)hooked_char_addBank, (IMP *)&orig_char_addBank);
    }
}

#pragma mark - 吸边悬浮球与功能面板 UI

static UIWindow *rm_active_key_window(void) {
    if (@available(iOS 13.0, *)) {
        for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
            if (scene.activationState == UISceneActivationStateForegroundActive &&
                [scene isKindOfClass:[UIWindowScene class]]) {
                UIWindowScene *ws = (UIWindowScene *)scene;
                for (UIWindow *w in ws.windows) {
                    if (w.isKeyWindow) return w;
                }
                if (ws.windows.firstObject) return ws.windows.firstObject;
            }
        }
    }
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    UIWindow *w = [UIApplication sharedApplication].keyWindow;
    if (!w) w = [UIApplication sharedApplication].windows.firstObject;
#pragma clang diagnostic pop
    return w;
}

@interface RMModPanelController : NSObject
@property (nonatomic, strong) UIButton *floatButton;
@property (nonatomic, strong) UIView *overlayView;
@property (nonatomic, strong) UITextField *tfCoin;
@property (nonatomic, strong) UITextField *tfToken;
@property (nonatomic, strong) UITextField *tfCash;
@property (nonatomic, strong) UITextField *tfBank;
@property (nonatomic, strong) UITextField *tfPoint;
@property (nonatomic, strong) UILabel *statusLabel;
@property (nonatomic, strong) UISwitch *lockSwitch;
@property (nonatomic, strong) UISwitch *unlockHookSwitch;
@property (nonatomic, strong) NSTimer *keepFrontTimer;
+ (instancetype)shared;
- (void)installFloatButtonIfNeeded;
@end

@implementation RMModPanelController

+ (instancetype)shared {
    static RMModPanelController *inst = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        inst = [[RMModPanelController alloc] init];
    });
    return inst;
}

- (void)installFloatButtonIfNeeded {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIWindow *win = rm_active_key_window();
        if (!win) return;

        if (!self.floatButton) {
            BOOL isPad = ([UIDevice currentDevice].userInterfaceIdiom == UIUserInterfaceIdiomPad);
            CGFloat sz = isPad ? 56.0 : 50.0;
            CGFloat startX = MAX(12.0, win.bounds.size.width - sz - 10.0);
            CGFloat startY = MAX(64.0, win.bounds.size.height * 0.62);
            UIButton *btn = [UIButton buttonWithType:UIButtonTypeCustom];
            btn.frame = CGRectMake(startX, startY, sz, sz);
            btn.layer.cornerRadius = sz * 0.5;
            btn.layer.borderWidth = 1.8;
            btn.layer.borderColor = [UIColor colorWithRed:1.0 green:0.84 blue:0.25 alpha:0.95].CGColor;
            btn.backgroundColor = [UIColor colorWithRed:0.10 green:0.12 blue:0.18 alpha:0.84];
            btn.layer.shadowColor = [UIColor blackColor].CGColor;
            btn.layer.shadowOpacity = 0.42;
            btn.layer.shadowOffset = CGSizeMake(0, 3);
            btn.layer.shadowRadius = 7;
            btn.alpha = 0.78;
            [btn setTitle:@"助手" forState:UIControlStateNormal];
            [btn setTitleColor:[UIColor colorWithRed:1.0 green:0.88 blue:0.35 alpha:1.0] forState:UIControlStateNormal];
            btn.titleLabel.font = [UIFont boldSystemFontOfSize:isPad ? 15 : 14];
            [btn addTarget:self action:@selector(onTapFloatButton) forControlEvents:UIControlEventTouchUpInside];

            UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(onPanFloatButton:)];
            [btn addGestureRecognizer:pan];

            self.floatButton = btn;
        }

        if (self.floatButton.superview != win) {
            [self.floatButton removeFromSuperview];
            [win addSubview:self.floatButton];
        }
        [self clampFloatButtonInView:win snapToEdge:NO];
        [win bringSubviewToFront:self.floatButton];

        if (!self.keepFrontTimer) {
            self.keepFrontTimer = [NSTimer scheduledTimerWithTimeInterval:1.5
                                                                   target:self
                                                                 selector:@selector(ensureButtonOnTop)
                                                                 userInfo:nil
                                                                  repeats:YES];
        }
    });
}

- (void)clampFloatButtonInView:(UIView *)superview snapToEdge:(BOOL)snap {
    if (!superview || !self.floatButton) return;
    CGFloat w = superview.bounds.size.width;
    CGFloat h = superview.bounds.size.height;
    if (w < 100 || h < 100) return;

    CGFloat halfW = self.floatButton.bounds.size.width * 0.5;
    CGFloat halfH = self.floatButton.bounds.size.height * 0.5;
    CGFloat marginX = 8.0;
    CGFloat minY = halfH + 20.0;
    CGFloat maxY = h - halfH - 16.0;

    CGPoint center = self.floatButton.center;
    center.y = MAX(minY, MIN(maxY, center.y));
    if (snap) {
        BOOL snapLeft = (center.x < w * 0.5);
        center.x = snapLeft ? (halfW + marginX) : (w - halfW - marginX);
        [UIView animateWithDuration:0.22
                              delay:0
                            options:UIViewAnimationOptionCurveEaseOut
                         animations:^{
            self.floatButton.center = center;
            self.floatButton.alpha = 0.72;
        } completion:nil];
    } else {
        center.x = MAX(halfW + marginX, MIN(w - halfW - marginX, center.x));
        self.floatButton.center = center;
    }
}

- (void)ensureButtonOnTop {
    UIWindow *win = rm_active_key_window();
    if (!win || !self.floatButton) return;
    if (self.floatButton.superview != win) {
        [win addSubview:self.floatButton];
    }
    [self clampFloatButtonInView:win snapToEdge:NO];
    if (!self.overlayView) {
        [win bringSubviewToFront:self.floatButton];
    } else {
        [win bringSubviewToFront:self.overlayView];
    }
}

- (void)onPanFloatButton:(UIPanGestureRecognizer *)pan {
    UIView *superview = self.floatButton.superview;
    if (!superview) return;
    if (pan.state == UIGestureRecognizerStateBegan) {
        self.floatButton.alpha = 1.0;
    }
    CGPoint delta = [pan translationInView:superview];
    CGPoint center = CGPointMake(self.floatButton.center.x + delta.x, self.floatButton.center.y + delta.y);
    CGFloat halfW = self.floatButton.bounds.size.width * 0.5;
    CGFloat halfH = self.floatButton.bounds.size.height * 0.5;
    center.x = MAX(halfW + 6, MIN(superview.bounds.size.width - halfW - 6, center.x));
    center.y = MAX(halfH + 18, MIN(superview.bounds.size.height - halfH - 12, center.y));
    self.floatButton.center = center;
    [pan setTranslation:CGPointZero inView:superview];

    if (pan.state == UIGestureRecognizerStateEnded || pan.state == UIGestureRecognizerStateCancelled) {
        [self clampFloatButtonInView:superview snapToEdge:YES];
    }
}

- (void)onTapFloatButton {
    if (self.overlayView) {
        [self dismissPanel];
    } else {
        [self showPanel];
    }
}

- (UIView *)buildRowWithTitle:(NSString *)title
                   textField:(UITextField * __strong *)outTF
                 currentText:(NSString *)currentText
                  quickTitle:(NSString *)quickTitle
                    quickTag:(NSInteger)quickTag
                     enabled:(BOOL)enabled {
    UIView *row = [[UIView alloc] init];
    row.translatesAutoresizingMaskIntoConstraints = NO;

    UILabel *lbl = [[UILabel alloc] init];
    lbl.translatesAutoresizingMaskIntoConstraints = NO;
    lbl.text = title;
    lbl.font = [UIFont boldSystemFontOfSize:13];
    lbl.textColor = enabled ? [UIColor whiteColor] : [UIColor colorWithWhite:0.55 alpha:1.0];
    [row addSubview:lbl];

    UITextField *tf = [[UITextField alloc] init];
    tf.translatesAutoresizingMaskIntoConstraints = NO;
    tf.backgroundColor = [UIColor colorWithWhite:1.0 alpha:enabled ? 0.12 : 0.05];
    tf.textColor = enabled ? [UIColor colorWithRed:1.0 green:0.92 blue:0.55 alpha:1.0] : [UIColor colorWithWhite:0.5 alpha:1.0];
    tf.font = [UIFont monospacedDigitSystemFontOfSize:13 weight:UIFontWeightMedium];
    tf.layer.cornerRadius = 6;
    tf.keyboardType = UIKeyboardTypeNumberPad;
    tf.textAlignment = NSTextAlignmentRight;
    tf.rightView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 8, 1)];
    tf.rightViewMode = UITextFieldViewModeAlways;
    tf.text = currentText;
    tf.enabled = enabled;
    [row addSubview:tf];
    if (outTF) *outTF = tf;

    UIButton *qBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    qBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [qBtn setTitle:quickTitle forState:UIControlStateNormal];
    qBtn.titleLabel.font = [UIFont boldSystemFontOfSize:12];
    [qBtn setTitleColor:[UIColor colorWithRed:0.10 green:0.12 blue:0.16 alpha:1.0] forState:UIControlStateNormal];
    qBtn.backgroundColor = enabled
        ? [UIColor colorWithRed:1.0 green:0.82 blue:0.25 alpha:1.0]
        : [UIColor colorWithWhite:0.35 alpha:1.0];
    qBtn.layer.cornerRadius = 6;
    qBtn.tag = quickTag;
    qBtn.enabled = enabled;
    [qBtn addTarget:self action:@selector(onTapQuickAdd:) forControlEvents:UIControlEventTouchUpInside];
    [row addSubview:qBtn];

    [NSLayoutConstraint activateConstraints:@[
        [row.heightAnchor constraintEqualToConstant:34],
        [lbl.leadingAnchor constraintEqualToAnchor:row.leadingAnchor],
        [lbl.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
        [lbl.widthAnchor constraintEqualToConstant:92],

        [qBtn.trailingAnchor constraintEqualToAnchor:row.trailingAnchor],
        [qBtn.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
        [qBtn.widthAnchor constraintEqualToConstant:66],
        [qBtn.heightAnchor constraintEqualToConstant:28],

        [tf.leadingAnchor constraintEqualToAnchor:lbl.trailingAnchor constant:6],
        [tf.trailingAnchor constraintEqualToAnchor:qBtn.leadingAnchor constant:-8],
        [tf.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
        [tf.heightAnchor constraintEqualToConstant:28],
    ]];

    return row;
}

- (UIView *)buildSwitchRowWithTitle:(NSString *)title
                               isOn:(BOOL)isOn
                             action:(SEL)action
                          outSwitch:(UISwitch * __strong *)outSw {
    UIView *row = [[UIView alloc] init];
    row.translatesAutoresizingMaskIntoConstraints = NO;

    UILabel *lbl = [[UILabel alloc] init];
    lbl.translatesAutoresizingMaskIntoConstraints = NO;
    lbl.text = title;
    lbl.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightMedium];
    lbl.textColor = [UIColor colorWithWhite:0.92 alpha:1.0];
    [row addSubview:lbl];

    UISwitch *sw = [[UISwitch alloc] init];
    sw.translatesAutoresizingMaskIntoConstraints = NO;
    sw.on = isOn;
    sw.onTintColor = [UIColor colorWithRed:0.25 green:0.78 blue:0.45 alpha:1.0];
    sw.transform = CGAffineTransformMakeScale(0.85, 0.85);
    [sw addTarget:self action:action forControlEvents:UIControlEventValueChanged];
    [row addSubview:sw];
    if (outSw) *outSw = sw;

    [NSLayoutConstraint activateConstraints:@[
        [row.heightAnchor constraintEqualToConstant:30],
        [lbl.leadingAnchor constraintEqualToAnchor:row.leadingAnchor],
        [lbl.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
        [sw.trailingAnchor constraintEqualToAnchor:row.trailingAnchor],
        [sw.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
    ]];
    return row;
}

- (void)showPanel {
    UIWindow *win = rm_active_key_window();
    if (!win) return;

    UIView *overlay = [[UIView alloc] initWithFrame:win.bounds];
    overlay.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    overlay.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.58];

    UITapGestureRecognizer *bgTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(onTapBackground:)];
    bgTap.cancelsTouchesInView = NO;
    [overlay addGestureRecognizer:bgTap];

    CGFloat cardW = MIN(([UIDevice currentDevice].userInterfaceIdiom == UIUserInterfaceIdiomPad) ? 430.0 : 380.0, win.bounds.size.width - 28.0);
    CGFloat cardH = MIN(520.0, win.bounds.size.height - 20.0);

    UIView *card = [[UIView alloc] init];
    card.translatesAutoresizingMaskIntoConstraints = NO;
    card.backgroundColor = [UIColor colorWithRed:0.10 green:0.12 blue:0.18 alpha:0.96];
    card.layer.cornerRadius = 14;
    card.layer.borderWidth = 1.2;
    card.layer.borderColor = [UIColor colorWithRed:1.0 green:0.84 blue:0.25 alpha:0.60].CGColor;
    card.tag = 9001;
    [overlay addSubview:card];

    [NSLayoutConstraint activateConstraints:@[
        [card.centerXAnchor constraintEqualToAnchor:overlay.centerXAnchor],
        [card.centerYAnchor constraintEqualToAnchor:overlay.centerYAnchor],
        [card.widthAnchor constraintEqualToConstant:cardW],
        [card.heightAnchor constraintLessThanOrEqualToConstant:cardH],
    ]];

    UIScrollView *scroll = [[UIScrollView alloc] init];
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    scroll.alwaysBounceVertical = NO;
    [card addSubview:scroll];

    UIStackView *stack = [[UIStackView alloc] init];
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 7;
    [scroll addSubview:stack];

    [NSLayoutConstraint activateConstraints:@[
        [scroll.topAnchor constraintEqualToAnchor:card.topAnchor constant:12],
        [scroll.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-12],
        [scroll.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:14],
        [scroll.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-14],

        [stack.topAnchor constraintEqualToAnchor:scroll.topAnchor],
        [stack.bottomAnchor constraintEqualToAnchor:scroll.bottomAnchor],
        [stack.leadingAnchor constraintEqualToAnchor:scroll.leadingAnchor],
        [stack.trailingAnchor constraintEqualToAnchor:scroll.trailingAnchor],
        [stack.widthAnchor constraintEqualToAnchor:scroll.widthAnchor],
    ]];

    // 标题栏
    UIView *header = [[UIView alloc] init];
    header.translatesAutoresizingMaskIntoConstraints = NO;
    UILabel *title = [[UILabel alloc] init];
    title.translatesAutoresizingMaskIntoConstraints = NO;
    title.text = @"大富翁4Fun 悬浮助手";
    title.font = [UIFont boldSystemFontOfSize:16];
    title.textColor = [UIColor colorWithRed:1.0 green:0.86 blue:0.32 alpha:1.0];
    [header addSubview:title];

    UIButton *closeBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    closeBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [closeBtn setTitle:@"收起" forState:UIControlStateNormal];
    [closeBtn setTitleColor:[UIColor colorWithWhite:0.85 alpha:1.0] forState:UIControlStateNormal];
    closeBtn.titleLabel.font = [UIFont boldSystemFontOfSize:14];
    [closeBtn addTarget:self action:@selector(dismissPanel) forControlEvents:UIControlEventTouchUpInside];
    [header addSubview:closeBtn];

    [NSLayoutConstraint activateConstraints:@[
        [header.heightAnchor constraintEqualToConstant:26],
        [title.leadingAnchor constraintEqualToAnchor:header.leadingAnchor],
        [title.centerYAnchor constraintEqualToAnchor:header.centerYAnchor],
        [closeBtn.trailingAnchor constraintEqualToAnchor:header.trailingAnchor],
        [closeBtn.centerYAnchor constraintEqualToAnchor:header.centerYAnchor],
    ]];
    [stack addArrangedSubview:header];

    // 读取当前数值
    int curCoin = rm_get_owned_coin();
    int curToken = rm_get_owned_token();
    id primaryChar = rm_get_primary_char();
    BOOL inGame = (primaryChar != nil);
    long long curMoney = inGame ? rm_call_ll(primaryChar, NSSelectorFromString(@"money")) : 0;
    long long curBank = inGame ? rm_call_ll(primaryChar, NSSelectorFromString(@"bank")) : 0;
    int curPoint = inGame ? rm_call_int(primaryChar, NSSelectorFromString(@"cardPoint")) : 0;

    [stack addArrangedSubview:[self buildRowWithTitle:@"大富翁币(金币)"
                                            textField:&_tfCoin
                                          currentText:[NSString stringWithFormat:@"%d", curCoin]
                                           quickTitle:@"+10万"
                                             quickTag:1
                                              enabled:YES]];

    [stack addArrangedSubview:[self buildRowWithTitle:@"元宝(代用券)"
                                            textField:&_tfToken
                                          currentText:[NSString stringWithFormat:@"%d", curToken]
                                           quickTitle:@"+10万"
                                             quickTag:2
                                              enabled:YES]];

    [stack addArrangedSubview:[self buildRowWithTitle:@"局内现金"
                                            textField:&_tfCash
                                          currentText:inGame ? [NSString stringWithFormat:@"%lld", curMoney] : @"未进入对局"
                                           quickTitle:@"+100万"
                                             quickTag:3
                                              enabled:inGame]];

    [stack addArrangedSubview:[self buildRowWithTitle:@"银行存款"
                                            textField:&_tfBank
                                          currentText:inGame ? [NSString stringWithFormat:@"%lld", curBank] : @"未进入对局"
                                           quickTitle:@"+100万"
                                             quickTag:4
                                              enabled:inGame]];

    [stack addArrangedSubview:[self buildRowWithTitle:@"局内点券"
                                            textField:&_tfPoint
                                          currentText:inGame ? [NSString stringWithFormat:@"%d", curPoint] : @"未进入对局"
                                           quickTitle:@"+1万"
                                             quickTag:5
                                              enabled:inGame]];

    // 开关区
    [stack addArrangedSubview:[self buildSwitchRowWithTitle:@"消费不减锁定 (仅真人玩家)"
                                                       isOn:gLockNoDecrease
                                                     action:@selector(onToggleLock:)
                                                  outSwitch:&_lockSwitch]];

    [stack addArrangedSubview:[self buildSwitchRowWithTitle:@"常驻全解锁 Hook (防云同步覆盖)"
                                                       isOn:gForceUnlockAll
                                                     action:@selector(onToggleUnlockHook:)
                                                  outSwitch:&_unlockHookSwitch]];

    // 货币应用 + 一键全满
    UIStackView *btnRow = [[UIStackView alloc] init];
    btnRow.axis = UILayoutConstraintAxisHorizontal;
    btnRow.spacing = 10;
    btnRow.distribution = UIStackViewDistributionFillEqually;
    btnRow.translatesAutoresizingMaskIntoConstraints = NO;
    [btnRow.heightAnchor constraintEqualToConstant:34].active = YES;

    UIButton *applyBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [applyBtn setTitle:@"应用货币修改" forState:UIControlStateNormal];
    [applyBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    applyBtn.titleLabel.font = [UIFont boldSystemFontOfSize:13.5];
    applyBtn.backgroundColor = [UIColor colorWithRed:0.18 green:0.55 blue:0.95 alpha:1.0];
    applyBtn.layer.cornerRadius = 8;
    [applyBtn addTarget:self action:@selector(onTapApply) forControlEvents:UIControlEventTouchUpInside];
    [btnRow addArrangedSubview:applyBtn];

    UIButton *maxBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [maxBtn setTitle:@"货币一键全满" forState:UIControlStateNormal];
    [maxBtn setTitleColor:[UIColor colorWithRed:0.10 green:0.12 blue:0.16 alpha:1.0] forState:UIControlStateNormal];
    maxBtn.titleLabel.font = [UIFont boldSystemFontOfSize:13.5];
    maxBtn.backgroundColor = [UIColor colorWithRed:1.0 green:0.82 blue:0.25 alpha:1.0];
    maxBtn.layer.cornerRadius = 8;
    [maxBtn addTarget:self action:@selector(onTapMaxAll) forControlEvents:UIControlEventTouchUpInside];
    [btnRow addArrangedSubview:maxBtn];

    [stack addArrangedSubview:btnRow];

    // 一键解锁全部（人物 / 皮肤 / 地图 / 载具 / 卡片 / 道具）
    UIButton *unlockBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    unlockBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [unlockBtn.heightAnchor constraintEqualToConstant:36].active = YES;
    [unlockBtn setTitle:@"一键解锁全部人物 / 皮肤 / 地图 / 载具 / 卡片 / 道具" forState:UIControlStateNormal];
    [unlockBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    unlockBtn.titleLabel.font = [UIFont boldSystemFontOfSize:12.5];
    unlockBtn.backgroundColor = [UIColor colorWithRed:0.18 green:0.72 blue:0.42 alpha:1.0];
    unlockBtn.layer.cornerRadius = 8;
    [unlockBtn addTarget:self action:@selector(onTapUnlockAll) forControlEvents:UIControlEventTouchUpInside];
    [stack addArrangedSubview:unlockBtn];

    // 状态提示
    UILabel *st = [[UILabel alloc] init];
    st.font = [UIFont systemFontOfSize:11];
    st.textColor = [UIColor colorWithRed:0.55 green:0.90 blue:0.65 alpha:1.0];
    st.textAlignment = NSTextAlignmentCenter;
    st.text = inGame
        ? @"已进入对局：支持全部 5 项货币修改与全内容一键解锁"
        : @"当前大厅/商城：可直接改大富翁币、元宝及一键解锁全内容";
    st.numberOfLines = 2;
    self.statusLabel = st;
    [stack addArrangedSubview:st];

    [win addSubview:overlay];
    self.overlayView = overlay;
}

- (void)onTapBackground:(UITapGestureRecognizer *)tap {
    UIView *card = [self.overlayView viewWithTag:9001];
    CGPoint pt = [tap locationInView:self.overlayView];
    if (card && !CGRectContainsPoint(card.frame, pt)) {
        [self.overlayView endEditing:YES];
        [self dismissPanel];
    } else {
        [self.overlayView endEditing:YES];
    }
}

- (void)dismissPanel {
    [self.overlayView removeFromSuperview];
    self.overlayView = nil;
}

- (void)onToggleLock:(UISwitch *)sw {
    gLockNoDecrease = sw.isOn;
    [[NSUserDefaults standardUserDefaults] setBool:gLockNoDecrease forKey:kRMModLockCurrencyKey];
    rm_defaults_sync();
    self.statusLabel.text = gLockNoDecrease
        ? @"已开启：花钱/买道具/交过路费均不会扣减货币"
        : @"已关闭消费不减锁定";
}

- (void)onToggleUnlockHook:(UISwitch *)sw {
    gForceUnlockAll = sw.isOn;
    [[NSUserDefaults standardUserDefaults] setBool:gForceUnlockAll forKey:kRMModUnlockAllKey];
    rm_defaults_sync();
    Class vsCls = objc_getClass("ViewSelect");
    rm_call_void((id)vsCls, NSSelectorFromString(@"updateInAppLock"));
    rm_call_void((id)vsCls, NSSelectorFromString(@"updateChar"));
    Class storeCls = objc_getClass("InAppStoreView");
    rm_call_void((id)storeCls, NSSelectorFromString(@"updateStoreItemsBtn"));
    self.statusLabel.text = gForceUnlockAll
        ? @"常驻全解锁 Hook 已开启：所有人物/皮肤/地图查询恒为已拥有"
        : @"常驻全解锁 Hook 已关闭（已写入本地存档的解锁仍然保留）";
}

- (void)onTapUnlockAll {
    [self.overlayView endEditing:YES];
    NSString *msg = rm_unlock_everything();
    self.unlockHookSwitch.on = gForceUnlockAll;
    self.statusLabel.text = msg;
}

- (void)onTapQuickAdd:(UIButton *)sender {
    [self.overlayView endEditing:YES];
    switch (sender.tag) {
        case 1: {
            long long next = (long long)rm_get_owned_coin() + 100000LL;
            if (next > 999999999LL) next = 999999999LL;
            rm_set_owned_coin((int)next);
            self.tfCoin.text = [NSString stringWithFormat:@"%d", (int)next];
            self.statusLabel.text = @"大富翁币 +100,000 已写入存档";
            break;
        }
        case 2: {
            long long next = (long long)rm_get_owned_token() + 100000LL;
            if (next > 999999999LL) next = 999999999LL;
            rm_set_owned_token((int)next);
            self.tfToken.text = [NSString stringWithFormat:@"%d", (int)next];
            self.statusLabel.text = @"元宝/代用券 +100,000 已写入存档";
            break;
        }
        case 3: {
            id ch = rm_get_primary_char();
            if (!ch) return;
            long long next = rm_call_ll(ch, NSSelectorFromString(@"money")) + 1000000LL;
            if (next > kRMCashSafeMax) next = kRMCashSafeMax;
            rm_apply_ingame_currency(next, 0, 0, YES, NO, NO);
            self.tfCash.text = [NSString stringWithFormat:@"%lld", next];
            self.statusLabel.text = @"局内现金 +1,000,000 已实时生效";
            break;
        }
        case 4: {
            id ch = rm_get_primary_char();
            if (!ch) return;
            long long next = rm_call_ll(ch, NSSelectorFromString(@"bank")) + 1000000LL;
            if (next > kRMCashSafeMax) next = kRMCashSafeMax;
            rm_apply_ingame_currency(0, next, 0, NO, YES, NO);
            self.tfBank.text = [NSString stringWithFormat:@"%lld", next];
            self.statusLabel.text = @"银行存款 +1,000,000 已实时生效";
            break;
        }
        case 5: {
            id ch = rm_get_primary_char();
            if (!ch) return;
            int next = rm_call_int(ch, NSSelectorFromString(@"cardPoint")) + 10000;
            if (next > 999999) next = 999999;
            rm_apply_ingame_currency(0, 0, next, NO, NO, YES);
            self.tfPoint.text = [NSString stringWithFormat:@"%d", next];
            self.statusLabel.text = @"局内点券 +10,000 已实时生效";
            break;
        }
        default:
            break;
    }
}

- (void)onTapApply {
    [self.overlayView endEditing:YES];

    if (self.tfCoin.text.length > 0) {
        rm_set_owned_coin((int)self.tfCoin.text.longLongValue);
    }
    if (self.tfToken.text.length > 0) {
        rm_set_owned_token((int)self.tfToken.text.longLongValue);
    }

    if (self.tfCash.enabled) {
        long long cash = self.tfCash.text.longLongValue;
        long long bank = self.tfBank.text.longLongValue;
        int pt = (int)self.tfPoint.text.longLongValue;
        rm_apply_ingame_currency(cash, bank, pt, YES, YES, YES);
    }

    self.statusLabel.text = @"全部货币修改已生效并同步保存";
}

- (void)onTapMaxAll {
    [self.overlayView endEditing:YES];

    int maxStore = 99999999;
    long long maxCash = 999999999LL;
    int maxPoint = 99999;

    rm_set_owned_coin(maxStore);
    rm_set_owned_token(maxStore);
    self.tfCoin.text = [NSString stringWithFormat:@"%d", maxStore];
    self.tfToken.text = [NSString stringWithFormat:@"%d", maxStore];

    if (self.tfCash.enabled) {
        rm_apply_ingame_currency(maxCash, maxCash, maxPoint, YES, YES, YES);
        self.tfCash.text = [NSString stringWithFormat:@"%lld", maxCash];
        self.tfBank.text = [NSString stringWithFormat:@"%lld", maxCash];
        self.tfPoint.text = [NSString stringWithFormat:@"%d", maxPoint];
    }

    self.statusLabel.text = @"货币一键全满完成（金币/元宝已持久化，局内数值已刷新）";
}

@end

#pragma mark - 动态库入口

__attribute__((constructor))
static void RMModEntry(void) {
    @autoreleasepool {
        NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
        gLockNoDecrease = [ud boolForKey:kRMModLockCurrencyKey];
        gForceUnlockAll = [ud boolForKey:kRMModUnlockAllKey];

        rm_install_hooks();

        [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidBecomeActiveNotification
                                                          object:nil
                                                           queue:[NSOperationQueue mainQueue]
                                                      usingBlock:^(NSNotification * _Nonnull note) {
            (void)note;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                [[RMModPanelController shared] installFloatButtonIfNeeded];
            });
        }];
    }
}

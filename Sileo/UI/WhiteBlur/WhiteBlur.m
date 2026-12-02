//
//  WhiteBlur.m
//  Supercharge
//
//  Created by Kabir Oberai on 28/01/18.
//  Copyright © 2018 Kabir Oberai. All rights reserved.
//

#import <UIKit/UIKit.h>
#import "ZKSwizzle.h"
#import "WhiteBlur.h"
#import "Sileo-Swift.h"
#import <objc/runtime.h>

static char SileoGlassOpticsKey;

static void applyGlassOptics(CALayer *layer, CGFloat face, CGFloat blur) {
    NSArray *filters = layer.filters;
    for (NSUInteger index = 0; index < filters.count; index++) {
        id filter = filters[index];
        @try {
            if (![[filter valueForKey:@"name"] isEqual:@"glassBackground"]) continue;
            NSDictionary *previous = objc_getAssociatedObject(filter, &SileoGlassOpticsKey);
            NSMutableDictionary *state = [NSMutableDictionary dictionary];
            id copy = nil;
            for (NSString *key in @[@"inputFaceOpacity", @"inputBlurRadius"]) {
                NSNumber *current = [filter valueForKey:key];
                if (![current isKindOfClass:NSNumber.class]) continue;
                NSArray *record = previous[key];
                NSNumber *original = record && fabs(current.doubleValue - [record[1] doubleValue]) < 0.0001 ? record[0] : current;
                NSNumber *target = @(original.doubleValue * ([key isEqual:@"inputFaceOpacity"] ? face : blur));
                state[key] = @[original, target];
                if (fabs(current.doubleValue - target.doubleValue) > 0.0001) {
                    if (!copy) copy = [filter copy];
                    [copy setValue:target forKey:key];
                }
            }
            if (copy) {
                NSMutableArray *updated = [layer.filters mutableCopy];
                updated[index] = copy;
                [CATransaction begin];
                [CATransaction setDisableActions:YES];
                layer.filters = updated;
                [CATransaction commit];
            }
            objc_setAssociatedObject(copy ?: filter, &SileoGlassOpticsKey, state, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        } @catch (NSException *exception) {
            // UIKit may change its private filter; keep the system material in that case.
        }
    }
    for (CALayer *child in layer.sublayers) applyGlassOptics(child, face, blur);
}

void SileoApplyGlassOptics(CALayer *layer) {
    CGFloat strength = UIAccessibilityIsReduceTransparencyEnabled() ? 1 : 0.6;
    applyGlassOptics(layer, strength, strength);
}

@interface _UIVisualEffectFilterEntry : NSObject
- (NSString *)filterName;
@end

static BOOL isSileoGlassSubview(UIView *view) {
    for (UIView *ancestor = view; ancestor; ancestor = ancestor.superview) {
        if (ancestor.tag == SILEO_GLASS_TAG) return YES;
    }
    return NO;
}

hook(_UIVisualEffectSubview)

- (void)setFilters:(NSArray *)filters {
    if (@available(iOS 26.0, *)) {
        _orig(void, filters);
        return;
    }
    // The floating glass owns its tint; the legacy 85% fill would hide its backdrop.
    if (isSileoGlassSubview((UIView *)self)) {
        _orig(void, filters);
        return;
    }
    if (@available(iOS 13, *)){
        if ([self isKindOfClass:NSClassFromString(@"_UIVisualEffectBackdropView")]) {
            NSMutableArray *filtersMutable = [filters mutableCopy];
            for (_UIVisualEffectFilterEntry *filter in filters){
                if ([[filter filterName] isEqualToString:@"luminanceCurveMap"] ||
                    [[filter filterName] isEqualToString:@"colorBrightness"]){
                    [filtersMutable removeObject:filter];
                }
            }
            _orig(void, filtersMutable);
            UIColor *backgroundColor = nil;
            if (SileoThemeManager.shared.currentTheme.preferredUserInterfaceStyle == 0) {
                backgroundColor = [UIColor colorWithRed:28.0/255.0 green:28.0/255.0 blue:30.0/255.0 alpha:0.85];
            } else if (SileoThemeManager.shared.currentTheme.preferredUserInterfaceStyle == 1) {
               backgroundColor = [UIColor colorWithWhite:1 alpha:0.85];
            } else {
               if (@available(iOS 13.0, *)) {
                   if (UITraitCollection.currentTraitCollection.userInterfaceStyle == UIUserInterfaceStyleDark) {
                       backgroundColor = [UIColor colorWithRed:28.0/255.0 green:28.0/255.0 blue:30.0/255.0 alpha:0.85];
                   } else {
                       backgroundColor = [UIColor colorWithWhite:1 alpha:0.85];
                   }
               } else {
                   backgroundColor = [UIColor colorWithWhite:1 alpha:0.85];
               }
            }
            [self setBackgroundColor:backgroundColor];
        } else {
            _orig(void, filters);
        }
    } else {
        _orig(void, filters);
    }
}

- (void)setBackgroundColor:(UIColor *)backgroundColor {
    if (isSileoGlassSubview((UIView *)self)) {
        _orig(void, backgroundColor);
        return;
    }
    if (@available(iOS 13, *)){
        
    } else {
        // don't hook the blur applying view itself, only the view in front of it
        if (![self isKindOfClass:NSClassFromString(@"_UIVisualEffectBackdropView")]) {
            // if any superview has WHITE_BLUR_TAG as its tag, make the UIVisualEffectView pure white rather than 97%
            for (UIView *search = (UIView *)self; search; search = search.superview) {
                if (search.tag == WHITE_BLUR_TAG) {
                    if (SileoThemeManager.shared.currentTheme.preferredUserInterfaceStyle == 0) {
                        backgroundColor = [UIColor colorWithRed:28.0/255.0 green:28.0/255.0 blue:30.0/255.0 alpha:0.85];
                    } else if (SileoThemeManager.shared.currentTheme.preferredUserInterfaceStyle == 1) {
                        backgroundColor = [UIColor colorWithWhite:1 alpha:0.85];
                    } else {
                        if (@available(iOS 13.0, *)) {
                            if (UITraitCollection.currentTraitCollection.userInterfaceStyle == UIUserInterfaceStyleDark) {
                                backgroundColor = [UIColor colorWithRed:28.0/255.0 green:28.0/255.0 blue:30.0/255.0 alpha:0.85];
                            } else {
                                backgroundColor = [UIColor colorWithWhite:1 alpha:0.85];
                            }
                        } else {
                            backgroundColor = [UIColor colorWithWhite:1 alpha:0.85];
                        }
                    }
                }
            }
        }
    }
    _orig(void, backgroundColor);
}

endhook

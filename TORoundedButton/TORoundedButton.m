//
//  TORoundedButton.m
//
//  Copyright 2019-2026 Timothy Oliver. All rights reserved.
//
//  Permission is hereby granted, free of charge, to any person obtaining a copy
//  of this software and associated documentation files (the "Software"), to
//  deal in the Software without restriction, including without limitation the
//  rights to use, copy, modify, merge, publish, distribute, sublicense, and/or
//  sell copies of the Software, and to permit persons to whom the Software is
//  furnished to do so, subject to the following conditions:
//
//  The above copyright notice and this permission notice shall be included in
//  all copies or substantial portions of the Software.
//
//  THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS
//  OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
//  FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
//  AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY,
//  WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR
//  IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

// Objective-C direct methods - https://nshipster.com/direct/
#define TOROUNDEDBUTTON_OBJC_DIRECT __attribute__((objc_direct))

#import "TORoundedButton.h"

// --------------------------------------------------------------------

static inline BOOL TORoundedButtonFloatIsZero(CGFloat value) {
    return (value > -FLT_EPSILON) && (value < FLT_EPSILON);
}

static inline BOOL TORoundedButtonFloatsMatch(CGFloat firstValue, CGFloat secondValue) {
    return fabs(firstValue - secondValue) < FLT_EPSILON;
}

static inline BOOL TORoundedButtonIsSolidBackground(TORoundedButtonBackgroundStyle backgroundStyle) {
    return backgroundStyle == TORoundedButtonBackgroundStyleSolid;
}

static inline BOOL TORoundedButtonIsTintableBackground(TORoundedButtonBackgroundStyle backgroundStyle) {
    return backgroundStyle != TORoundedButtonBackgroundStyleBlur;
}

// --------------------------------------------------------------------

@implementation TORoundedButton {
    /** Hold on to a global state for whether we are tapped
     or not because the state can change before blocks complete. */
    BOOL _isTapped;

    /** A hosting container holding all of the view content that tap animations are applied to. */
    UIView *_containerView;

    /** Only caller-supplied content should determine its own size. */
    BOOL _hasCustomContentView;

    /** If `text` is set, the internally managed title label to show it. */
    UILabel *_titleLabel;

    /** A background view that displays the rounded box behind the button text. */
    UIView *_backgroundView;

#ifdef __IPHONE_26_0
    /** Maintain a reference to the corner configuration in case we swap out the background view */
    UICornerConfiguration *_cornerConfiguration API_AVAILABLE(ios(26.0));
#endif

    /** The current haptic feedback generator that will play vibrations when the button is tapped. */
    UIImpactFeedbackGenerator *_impactGenerator;
}

// We redlared `tintColor` in the header to make it more obvious that's how
// you control the background color. Skip synthesizing any accessors in here.
@dynamic tintColor;

#pragma mark - View Creation -

- (instancetype)init {
    if (self = [self initWithFrame:(CGRect){0,0, 288.0f, 52.0f}]) { }
    return self;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (self = [super initWithFrame:frame]) {
        _contentView = [UIView new];
        [self _roundedButtonCommonInit];
    }

    return self;
}

- (instancetype)initWithCoder:(NSCoder *)aDecoder {
    if (self = [super initWithCoder:aDecoder]) {
        _contentView = [UIView new];
        [self _roundedButtonCommonInit];
    }

    return self;
}

- (instancetype)initWithContentView:(__kindof UIView *)contentView {
    if (self = [super initWithFrame:contentView.bounds]) {
        _contentView = contentView;
        _hasCustomContentView = YES;
        [self _roundedButtonCommonInit];
    }
    return self;
}

- (instancetype)initWithText:(NSString *)text {
    if (self = [super initWithFrame:(CGRect){0,0, 288.0f, 52.0f}]) {
        _contentView = [UIView new];
        [self _roundedButtonCommonInit];
        [self _makeTitleLabelIfNeeded];
        _titleLabel.text = text;
        [_titleLabel sizeToFit];
    }

    return self;
}

- (void)_roundedButtonCommonInit TOROUNDEDBUTTON_OBJC_DIRECT {
    // Default properties (Make sure they're not overriding IB)
    _tappedTextAlpha = (_tappedTextAlpha > FLT_EPSILON) ?: 1.0f;
    _tapDownAnimationDuration = (_tapDownAnimationDuration > FLT_EPSILON) ?: 0.1f;
    _tapUpAnimationDuration = (_tapUpAnimationDuration > FLT_EPSILON) ?: 0.4f;
    _tappedButtonScale = (_tappedButtonScale > FLT_EPSILON) ?: 0.97f;
    _tappedTintColorBrightnessOffset = !TORoundedButtonFloatIsZero(_tappedTintColorBrightnessOffset) ?: 0.25f;
    _contentInset = (UIEdgeInsets){15.0, 15.0, 15.0, 15.0};
    _blurStyle = UIBlurEffectStyleDark;
    _impactStyle = TORoundedButtonImpactStyleMedium;

    // Set the corner radius depending on system version
#ifdef __IPHONE_26_0
    if (@available(iOS 26.0, *)) {
        _backgroundStyle = TORoundedButtonBackgroundStyleGlass;
        _cornerConfiguration = [UICornerConfiguration capsuleConfiguration];
    } else {
        _cornerRadius = (_cornerRadius > FLT_EPSILON) ?: 12.0f;
    }
#else
    _cornerRadius = (_cornerRadius > FLT_EPSILON) ?: 12.0f;
#endif

#ifdef __IPHONE_13_0
    if (@available(iOS 13.0, *)) { _blurStyle = UIBlurEffectStyleSystemThinMaterial; }
#endif

    // Set the tapped tint color if we've set to dynamically calculate it
    [self _updateTappedTintColorForTintColor];

    // Create the container view that holds all of the views for animations.
    _containerView = [[UIView alloc] initWithFrame:self.bounds];
    _containerView.backgroundColor = [UIColor clearColor];
    _containerView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _containerView.userInteractionEnabled = NO;
    [self addSubview:_containerView];

    // The foreground content view
    [_containerView addSubview:_contentView];

    // Create action events for all possible interactions with this control
    [self addTarget:self action:@selector(_didTouchDownInside) forControlEvents:UIControlEventTouchDown|UIControlEventTouchDownRepeat];
    [self addTarget:self action:@selector(_didTouchUpInside:event:) forControlEvents:UIControlEventTouchUpInside];
    [self addTarget:self action:@selector(_didDragOutside) forControlEvents:UIControlEventTouchDragExit|UIControlEventTouchCancel];
    [self addTarget:self action:@selector(_didDragInside) forControlEvents:UIControlEventTouchDragEnter];
}

- (void)_makeTitleLabelIfNeeded TOROUNDEDBUTTON_OBJC_DIRECT {
    if (_titleLabel) { return; }

    // Make the font bold, and opt it into Dynamic Type sizing
    UIFontMetrics *const metrics = [[UIFontMetrics alloc] initForTextStyle:UIFontTextStyleBody];
    UIFont *const buttonFont = [metrics scaledFontForFont:[UIFont systemFontOfSize:17.0f weight:UIFontWeightBold]];

    // Configure the title label
    _titleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    _titleLabel.textAlignment = NSTextAlignmentCenter;
    _titleLabel.textColor = [UIColor whiteColor];
    _titleLabel.font = buttonFont;
    _titleLabel.adjustsFontForContentSizeCategory = YES;
    _titleLabel.backgroundColor = [self _labelBackgroundColor];
    _titleLabel.text = @"Button";
    _titleLabel.numberOfLines = 0;
    [_contentView addSubview:_titleLabel];
}

- (UIView *)_makeBackgroundViewWithStyle:(TORoundedButtonBackgroundStyle)style TOROUNDEDBUTTON_OBJC_DIRECT {
    UIView *backgroundView = nil;
    if (!TORoundedButtonIsSolidBackground(style)) {
        // Create a glass or blur style based on the associated style
        UIVisualEffect *effect = nil;
#ifdef __IPHONE_26_0
        if (@available(iOS 26.0, *)) {
            if (style == TORoundedButtonBackgroundStyleGlass) {
                UIGlassEffect *const glassEffect = [UIGlassEffect effectWithStyle:_glassStyle];
                glassEffect.tintColor = self.tintColor;
                effect = glassEffect;
            }
        }
#endif
        if (effect == nil) {
            UIBlurEffect *const blurEffect = [UIBlurEffect effectWithStyle:_blurStyle];
            effect = blurEffect;
        }
        backgroundView = [[UIVisualEffectView alloc] initWithEffect:effect];
    } else {
        backgroundView = [[UIView alloc] initWithFrame:CGRectZero];
        backgroundView.backgroundColor = self.tintColor;
    }
    backgroundView.frame = self.bounds;
    backgroundView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;

    backgroundView.clipsToBounds = !TORoundedButtonIsSolidBackground(style);
#ifdef __IPHONE_26_0
    if (@available(iOS 26.0, *)) {
        backgroundView.cornerConfiguration = _cornerConfiguration;
    } else {
        backgroundView.layer.cornerRadius = _cornerRadius;
    }
#else
    backgroundView.layer.cornerRadius = _cornerRadius;
#endif

#ifdef __IPHONE_13_0
    if (@available(iOS 13.0, *)) { backgroundView.layer.cornerCurve = kCACornerCurveContinuous; }
#endif
    return backgroundView;
}

- (UIImpactFeedbackGenerator *)_makeImpactGeneratorWithStyle:(TORoundedButtonImpactStyle)style TOROUNDEDBUTTON_OBJC_DIRECT {
    if (style == TORoundedButtonImpactStyleNone) {
        return nil;
    }

    const UIImpactFeedbackStyle impactStyle = (UIImpactFeedbackStyle)style;
    if (@available(iOS 17.5, *)) {
        return [UIImpactFeedbackGenerator feedbackGeneratorWithStyle:impactStyle forView:self];
    }

    return [[UIImpactFeedbackGenerator alloc] initWithStyle:impactStyle];
}

#pragma mark - View Lifecycle -

- (void)didMoveToSuperview {
    [super didMoveToSuperview];
    if (self.superview == nil || _backgroundView != nil) {
        return;
    }

    // Defer making the background until we're added to the subview in case the user changes it
    _backgroundView = [self _makeBackgroundViewWithStyle:_backgroundStyle];
    [_containerView insertSubview:_backgroundView atIndex:0];

    // If the button has been configured to set up an impact generator, create it now.
    if (_impactStyle != TORoundedButtonImpactStyleNone && !_impactGenerator) {
        _impactGenerator = [self _makeImpactGeneratorWithStyle:_impactStyle];
    }
}

- (void)tintColorDidChange {
    [super tintColorDidChange];
    // A tint inherited from a superview can change without a call to setTintColor:.
    [self _updateTappedTintColorForTintColor];
    if (!TORoundedButtonIsTintableBackground(_backgroundStyle)) { return; }
    _titleLabel.backgroundColor = [self _labelBackgroundColor];
    [self _setBackgroundTintColor:self.tintColor];
    [self setNeedsLayout];
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self setNeedsLayout];
    if (@available(iOS 13.0, *)) {
        if ([previousTraitCollection hasDifferentColorAppearanceComparedToTraitCollection:self.traitCollection]) {
            [self _updateTappedTintColorForTintColor];
        }
    }
}

#pragma mark - View Layout -

- (void)layoutSubviews {
    [super layoutSubviews];

    // Determine the content view's available maximum size accounting for the insetting
    const CGSize boundsSize = self.bounds.size;
    CGRect contentBounds = UIEdgeInsetsInsetRect(_containerView.bounds, _contentInset);
    contentBounds.size.width = MAX(0, contentBounds.size.width);
    contentBounds.size.height = MAX(0, contentBounds.size.height);

    // A plain UIView reports its current size, initially zero. Give the built-in
    // container the full inset bounds so its subviews can lay themselves out.
    UIView *const contentView = _overrideContentView ?: _contentView;
    if (_overrideContentView || _hasCustomContentView) {
        CGRect frame = contentBounds;
        frame.size = [contentView sizeThatFits:contentBounds.size];
        frame.origin.x = (boundsSize.width - frame.size.width) * 0.5f;
        frame.origin.y = (boundsSize.height - frame.size.height) * 0.5f;
        contentView.frame = CGRectIntegral(frame);
    } else {
        contentView.frame = contentBounds;
    }

    // Lay out the title label
    if (!_titleLabel) { return; }
    // Seed the label with the available content width first; otherwise a stale,
    // too-narrow frame makes sizeToFit wrap the text onto multiple lines even
    // when there is plenty of horizontal room.
    CGRect labelFrame = _titleLabel.frame;
    labelFrame.size = contentBounds.size;
    _titleLabel.frame = labelFrame;
    [_titleLabel sizeToFit];
    _titleLabel.center = (CGPoint){
        .x = CGRectGetMidX(_contentView.bounds),
        .y = CGRectGetMidY(_contentView.bounds)
    };
    _titleLabel.frame = CGRectIntegral(_titleLabel.frame);
}

// We need to declare this since we explicitly define it in the header
- (void)sizeToFit { [super sizeToFit]; }

- (CGSize)sizeThatFits:(CGSize)size {
    const CGFloat horizontalPadding = (_contentInset.left + _contentInset.right);
    const CGFloat verticalPadding = (_contentInset.top + _contentInset.bottom);
    const CGSize contentSize = CGSizeMake(size.width - horizontalPadding, size.height - verticalPadding);
    CGSize newSize = CGSizeZero;

    // Check to see if the content view was overridden with custom class that implements its own sizing method.
    const BOOL isMethodOverridden = [_contentView methodForSelector:@selector(sizeThatFits:)] !=
                                        [UIView instanceMethodForSelector:@selector(sizeThatFits:)];
    if (isMethodOverridden) {
        newSize = [_contentView sizeThatFits:size];
    } else if (_contentView.subviews.count == 1) {
        // When there is 1 view, we can reliably scale the whole view around it.
        newSize = [_contentView.subviews.firstObject sizeThatFits:contentSize];
    } else if (_contentView.subviews.count > 1) {
        // For multiple subviews, work out the bounds of all of the views and scale the button to fit
        for (UIView *view in _contentView.subviews) {
            newSize.width = MAX(CGRectGetMaxX(view.frame), newSize.width);
            newSize.height = MAX(CGRectGetMaxY(view.frame), newSize.height);
        }
    }

    newSize.width += horizontalPadding;
    newSize.height += verticalPadding;
    return newSize;
}

- (CGFloat)minimumWidth {
    return [self sizeThatFits:(CGSize){1.0e6, 1.0e6}].width;
}

#pragma mark - Interaction -

- (void)_didTouchDownInside {
    _isTapped = YES;

    // Preheat the impact generator to prepare playing it when we tap up.
    [_impactGenerator prepare];

    // The user touched their finger down into the button bounds
    [self _setLabelAlphaTappedAnimated:NO];
    [self _setBackgroundColorTappedAnimated:YES];
    [self _setButtonScaledTappedAnimated:YES];
}

- (void)_didTouchUpInside:(id)sender event:(UIEvent *)event {
    _isTapped = NO;

    // Play the impact to lock in that the user committed to this action.
    if (@available(iOS 17.5, *)) {
        const CGPoint touchPoint = [event.allTouches.anyObject locationInView:self];
        [_impactGenerator impactOccurredAtLocation:touchPoint];
    } else {
        [_impactGenerator impactOccurred];
    }

    // The user lifted their finger up from inside the button bounds
    [self _setLabelAlphaTappedAnimated:YES];
    [self _setBackgroundColorTappedAnimated:YES];
    [self _setButtonScaledTappedAnimated:YES];

    // Send the semantic button action for apps relying on this action
    [self sendActionsForControlEvents:UIControlEventPrimaryActionTriggered];

    // Broadcast the tap event to all subscribed objects.
    if (_tappedHandler) { _tappedHandler(); }
    [_delegate roundedButtonDidTap:self];
}

- (void)_didDragOutside {
    _isTapped = NO;

    // After tapping down, without releasing, the user dragged their finger outside the bounds
    [self _setLabelAlphaTappedAnimated:YES];
    [self _setBackgroundColorTappedAnimated:YES];
    [self _setButtonScaledTappedAnimated:YES];
}

- (void)_didDragInside {
    _isTapped = YES;

    // After dragging out, without releasing, they dragged back in
    [self _setLabelAlphaTappedAnimated:YES];
    [self _setBackgroundColorTappedAnimated:YES];
    [self _setButtonScaledTappedAnimated:YES];
}

#pragma mark - Animation -

- (void)_performTapAnimation:(void (^)(void))animations
                  completion:(void (^_Nullable)(BOOL finished))completion TOROUNDEDBUTTON_OBJC_DIRECT {
    [UIView animateWithDuration:_isTapped ? _tapDownAnimationDuration : _tapUpAnimationDuration
                          delay:0.0f
         usingSpringWithDamping:1.0f
          initialSpringVelocity:0.5f
                        options:UIViewAnimationOptionBeginFromCurrentState
                     animations:animations
                     completion:completion];
}

- (void)_setBackgroundColorTappedAnimated:(BOOL)animated TOROUNDEDBUTTON_OBJC_DIRECT {
    if (!_tappedTintColor || !TORoundedButtonIsTintableBackground(_backgroundStyle)) { return; }

    UIColor *const destinationColor = _isTapped ? _tappedTintColor : self.tintColor;
    void (^animationBlock)(void) = ^{
        [self _setBackgroundTintColor:destinationColor];
    };

    void (^completionBlock)(BOOL) = ^(BOOL completed){
        if (completed == NO) { return; }
        self->_titleLabel.backgroundColor = [self _labelBackgroundColor];
    };

    if (!animated) {
        animationBlock();
        completionBlock(YES);
    } else {
        _titleLabel.backgroundColor = [UIColor clearColor];
        [self _performTapAnimation:animationBlock completion:completionBlock];
    }
}

- (void)_setLabelAlphaTappedAnimated:(BOOL)animated TOROUNDEDBUTTON_OBJC_DIRECT {
    if (_tappedTextAlpha > 1.0f - FLT_EPSILON) { return; }

    const CGFloat alpha = _isTapped ? _tappedTextAlpha : 1.0f;
    void (^animationBlock)(void) = ^{
        self->_titleLabel.alpha = alpha;
    };

    if (!animated) {
        [_titleLabel.layer removeAnimationForKey:@"opacity"];
        animationBlock();
        return;
    }

    _titleLabel.backgroundColor = [UIColor clearColor];
    [self _performTapAnimation:animationBlock completion:nil];
}

- (void)_setButtonScaledTappedAnimated:(BOOL)animated TOROUNDEDBUTTON_OBJC_DIRECT {
    if (_tappedButtonScale < FLT_EPSILON) { return; }

    const CGFloat scale = _isTapped ? _tappedButtonScale : 1.0f;
    void (^animationBlock)(void) = ^{
        self->_containerView.transform = CGAffineTransformScale(CGAffineTransformIdentity, scale, scale);
    };

    if (!animated) {
        animationBlock();
        return;
    }

    [self _performTapAnimation:animationBlock completion:nil];
}

#pragma mark - Public Accessors -

- (void)setContentInset:(UIEdgeInsets)contentInset {
    if (UIEdgeInsetsEqualToEdgeInsets(_contentInset, contentInset)) { return; }
    _contentInset = contentInset;
    [self setNeedsLayout];
}

- (void)setContentView:(UIView *)contentView {
    if (_contentView == contentView) { return; }

    _titleLabel = nil;
    [_contentView removeFromSuperview];
    _hasCustomContentView = contentView != nil;
    _contentView = contentView ?: [UIView new];
    [_containerView addSubview:_contentView];
    [self setNeedsLayout];
}

- (void)setOverrideContentView:(UIView *)overrideContentView {
    if (_overrideContentView == overrideContentView) { return; }
    if (_overrideContentView != nil) {
        [_overrideContentView removeFromSuperview];
    }

    _overrideContentView = overrideContentView;

    if (_overrideContentView != nil) {
        _contentView.hidden = YES;
        [_containerView addSubview:_overrideContentView];
    } else {
        _contentView.hidden = NO;
    }
    [self setNeedsLayout];
}

- (void)setAttributedText:(NSAttributedString *)attributedText {
    [self _makeTitleLabelIfNeeded];
    _titleLabel.attributedText = attributedText;
    [_titleLabel sizeToFit];
    [self setNeedsLayout];
}

- (NSAttributedString *)attributedText { return _titleLabel.attributedText; }

- (void)setText:(NSString *)text {
    [self _makeTitleLabelIfNeeded];
    _titleLabel.text = text;
    [_titleLabel sizeToFit];
    [self setNeedsLayout];
}

- (NSString *)text { return _titleLabel.text; }

- (void)setTextFont:(UIFont *)textFont {
    _titleLabel.font = textFont;
    self.textPointSize = 0.0f; // Reset the IB text point size back to disabled
}
- (UIFont *)textFont { return _titleLabel.font; }

- (void)setTextColor:(UIColor *)textColor {
    _titleLabel.textColor = textColor;
}
- (UIColor *)textColor { return _titleLabel.textColor; }

- (void)setTextPointSize:(CGFloat)textPointSize {
    if (_textPointSize == textPointSize) { return; }
    _textPointSize = textPointSize;
    _titleLabel.font = [UIFont boldSystemFontOfSize:textPointSize];
    [self setNeedsLayout];
}

- (void)setTintColor:(UIColor *)tintColor {
    [super setTintColor:tintColor];
    [self _updateTappedTintColorForTintColor];
    [self _setBackgroundTintColor:tintColor];
    _titleLabel.backgroundColor = [self _labelBackgroundColor];
    [self setNeedsLayout];
}

- (void)setTappedTintColor:(UIColor *)tappedTintColor {
    if (_tappedTintColor == tappedTintColor) { return; }
    _tappedTintColor = tappedTintColor;
    _tappedTintColorBrightnessOffset = 0.0f;
    [self setNeedsLayout];
}

- (void)setTappedTintColorBrightnessOffset:(CGFloat)tappedTintColorBrightnessOffset {
    if (TORoundedButtonFloatsMatch(_tappedTintColorBrightnessOffset, 
                                       tappedTintColorBrightnessOffset)) { return; }

    _tappedTintColorBrightnessOffset = tappedTintColorBrightnessOffset;
    [self _updateTappedTintColorForTintColor];
    [self setNeedsLayout];
}

- (void)setCornerRadius:(CGFloat)cornerRadius {
    // Make sure the corner radius doesn't match
    if (fabs(cornerRadius - _cornerRadius) < FLT_EPSILON) {
        return;
    }

    _cornerRadius = cornerRadius;

#ifdef __IPHONE_26_0
    if (@available(iOS 26.0, *)) {
        UICornerRadius *const radius = [UICornerRadius fixedRadius:_cornerRadius];
        _cornerConfiguration = [UICornerConfiguration configurationWithUniformRadius:radius];
        _backgroundView.cornerConfiguration = _cornerConfiguration;
    } else {
        _backgroundView.layer.cornerRadius = _cornerRadius;
        _backgroundView.layer.masksToBounds = !TORoundedButtonIsSolidBackground(_backgroundStyle);
    }
#else
    _backgroundView.layer.cornerRadius = _cornerRadius;
#endif
    [self setNeedsLayout];
}

#ifdef __IPHONE_26_0
- (void)setCornerConfiguration:(UICornerConfiguration *)cornerConfiguration {
    if (_cornerConfiguration == cornerConfiguration) { return; }
    _cornerConfiguration = cornerConfiguration;
    _backgroundView.cornerConfiguration = _cornerConfiguration;
}

- (UICornerConfiguration *)cornerConfiguration {
    return _cornerConfiguration;
}
#endif

- (void)setBackgroundStyle:(TORoundedButtonBackgroundStyle)backgroundStyle {
    if (_backgroundStyle == backgroundStyle) { return; }
    _backgroundStyle = backgroundStyle;
    [_backgroundView removeFromSuperview];
    _backgroundView = [self _makeBackgroundViewWithStyle:_backgroundStyle];
    [_containerView insertSubview:_backgroundView atIndex:0];
    _titleLabel.backgroundColor = [self _labelBackgroundColor];
    [self setNeedsLayout];
}

- (void)setBlurStyle:(UIBlurEffectStyle)blurStyle {
    if (_blurStyle == blurStyle) {
        return;
    }

    _blurStyle = blurStyle;
    if (_backgroundStyle != TORoundedButtonBackgroundStyleBlur || ![_backgroundView isKindOfClass:[UIVisualEffectView class]]) {
        return;
    }

    UIVisualEffectView *const blurView = (UIVisualEffectView *)_backgroundView;
    [blurView setEffect:[UIBlurEffect effectWithStyle:_blurStyle]];
}

#ifdef __IPHONE_26_0
- (void)setGlassStyle:(UIGlassEffectStyle)glassStyle {
    if (_glassStyle == glassStyle) { return; }
    _glassStyle = glassStyle;

    if (_backgroundStyle != TORoundedButtonBackgroundStyleGlass || ![_backgroundView isKindOfClass:[UIVisualEffectView class]]) {
        return;
    }

    UIGlassEffect *const glassEffect = [UIGlassEffect effectWithStyle:_glassStyle];
    glassEffect.tintColor = self.tintColor;

    UIVisualEffectView *const effectView = (UIVisualEffectView *)_backgroundView;
    [effectView setEffect:glassEffect];
}
#endif

- (void)setEnabled:(BOOL)enabled {
    [super setEnabled:enabled];
    _containerView.alpha = enabled ? 1 : 0.4;
}

- (void)setImpactStyle:(TORoundedButtonImpactStyle)impactStyle {
    if (_impactStyle == impactStyle) { return; }
    _impactStyle = impactStyle;
    _impactGenerator = [self _makeImpactGeneratorWithStyle:impactStyle];
}

#pragma mark - Private -

- (void)_setBackgroundTintColor:(UIColor *)tintColor TOROUNDEDBUTTON_OBJC_DIRECT {
    if (_backgroundStyle == TORoundedButtonBackgroundStyleBlur) {
        return;
    }
#ifdef __IPHONE_26_0
    if (@available(iOS 26.0, *)) {
        if (_backgroundStyle == TORoundedButtonBackgroundStyleGlass) {
            UIGlassEffect *effect = [UIGlassEffect effectWithStyle:_glassStyle];
            effect.tintColor = tintColor;
            [(UIVisualEffectView *)_backgroundView setEffect:effect];
        } else {
            _backgroundView.backgroundColor = tintColor;
        }
    } else {
        _backgroundView.backgroundColor = tintColor;
    }
#else
    _backgroundView.backgroundColor = tintColor;
#endif
}

- (void)_updateTappedTintColorForTintColor TOROUNDEDBUTTON_OBJC_DIRECT {
    if (TORoundedButtonFloatIsZero(_tappedTintColorBrightnessOffset)) {
        return;
    }

    UIColor *tintColor = self.tintColor;
    if (@available(iOS 13.0, *)) {
        tintColor = [tintColor resolvedColorWithTraitCollection:self.traitCollection];
    }
    _tappedTintColor = [self _brightnessAdjustedColorWithColor:tintColor
                                                        amount:_tappedTintColorBrightnessOffset];
}

- (UIColor *)_labelBackgroundColor TOROUNDEDBUTTON_OBJC_DIRECT {
    // Always return clear if we're not overlaying on a completely solid background
    if (_isTapped || !TORoundedButtonIsSolidBackground(_backgroundStyle)) { return [UIColor clearColor]; }
    const BOOL isClear = CGColorGetAlpha(self.tintColor.CGColor) < (1.0f - FLT_EPSILON);
    return isClear ? [UIColor clearColor] : self.tintColor;
}

- (UIColor *)_brightnessAdjustedColorWithColor:(UIColor *)color amount:(CGFloat)amount TOROUNDEDBUTTON_OBJC_DIRECT {
    // Clamp provided value just in case
    amount = fmaxf(0.0, fminf(amount, 1.0));

    CGFloat h = 0, s = 0, b = 0, a = 0;
    if (![color getHue:&h saturation:&s brightness:&b alpha:&a]) { return color; }

    // Zones:
    //  - RED   - 0.0 / 1.0
    //  - GREEN - 0.33
    //  - BLUE  - 0.66
    BOOL isRed   = (h < 0.05f || h > 0.95f);
    BOOL isGreen = (h > 0.25f && h < 0.45f);
    BOOL isBlue  = (h > 0.55f && h < 0.75f);

    CGFloat hueShift      = 0.0f;
    CGFloat satBoost      = 0.0f;
    CGFloat brightnessAdd = 0.0f;

    if (isRed) {
        // systemRed - nudge toward orange/yellow, slightly brighter, modest sat
        hueShift      =  0.08f * amount;  // towards yellow
        satBoost      =  0.10f * amount;
        brightnessAdd =  0.18f * amount;
    }
    else if (isGreen) {
        // systemGreen - nudge toward yellow-green, clearly brighter + more vivid
        hueShift      = -0.08f * amount;  // toward yellow-green
        satBoost      =  0.25f * amount;  // push harder here
        brightnessAdd =  0.22f * amount;  // stronger lift so it’s clearly changed
    }
    else if (isBlue) {
        // systemBlue - nudge toward cyan, bright + vivid
        hueShift      = -0.06f * amount;  // toward cyan
        satBoost      =  0.18f * amount;
        brightnessAdd =  0.18f * amount;
    }
    else {
        // Everything else: mild generic brighten + hue wobble
        hueShift      = -0.03f * amount;
        satBoost      =  0.15f * amount;
        brightnessAdd =  0.18f * amount;
    }

    // Greys and other near-neutral colours carry a meaningless hue plus a faint
    // undertone (e.g. systemGray leans slightly blue). Boosting their saturation
    // amplifies that undertone into a visible tint, so scale the hue/saturation
    // changes by how saturated the source already is — leaving brightness alone.
    const CGFloat colorfulness = fminf(s / 0.15f, 1.0f);
    hueShift *= colorfulness;
    satBoost *= colorfulness;

    // Apply hue shift with wrapping
    CGFloat newH = h + hueShift;
    if (newH < 0.0f) { newH += 1.0f; }
    if (newH > 1.0f) { newH -= 1.0f; }

    // Brighten: constant bump + small relative lift if not already maxed
    CGFloat newB = b + brightnessAdd + (1.0f - b) * 0.2f * amount;
    newB = fminf(newB, 1.0f);

    // Saturation boost, clamped
    CGFloat newS = s + satBoost;
    newS = fminf(newS, 1.0f);

    return [UIColor colorWithHue:newH saturation:newS brightness:newB alpha:a];
}

@end

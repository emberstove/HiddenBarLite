// make_icon.m —— 矢量绘制 HiddenBarLite 应用图标，输出 AppIcon.iconset 与预览图
// 构建：clang -fobjc-arc -Os -framework Cocoa -framework ImageIO -o make_icon make_icon.m
// 用法：./make_icon <输出目录>
// 可选环境变量：ICON_STYLE=round 把右侧三个小方块换成圆点

#import <Cocoa/Cocoa.h>
#import <ImageIO/ImageIO.h>

static const CGFloat kCanvas = 1024.0;

static CGPathRef squirclePath(CGRect r, CGFloat n) {
    // 超椭圆（squircle）：|x|^n + |y|^n = 1，n≈5 接近 macOS 连续圆角
    CGMutablePathRef p = CGPathCreateMutable();
    const int steps = 720;
    for (int i = 0; i <= steps; i++) {
        CGFloat t = M_PI * 2.0 * i / steps;
        CGFloat c = cos(t), s = sin(t);
        CGFloat x = r.origin.x + r.size.width / 2.0 + r.size.width / 2.0 * (c < 0 ? -1.0 : 1.0) * pow(fabs(c), 2.0 / n);
        CGFloat y = r.origin.y + r.size.height / 2.0 + r.size.height / 2.0 * (s < 0 ? -1.0 : 1.0) * pow(fabs(s), 2.0 / n);
        if (i == 0) CGPathMoveToPoint(p, NULL, x, y);
        else CGPathAddLineToPoint(p, NULL, x, y);
    }
    CGPathCloseSubpath(p);
    return p;
}

static void fillPathLinear(CGContextRef ctx, CGPathRef path, CGColorSpaceRef cs,
                           const CGFloat *comps, const CGFloat *locs, size_t count,
                           CGPoint p0, CGPoint p1) {
    CGGradientRef g = CGGradientCreateWithColorComponents(cs, comps, locs, count);
    CGContextSaveGState(ctx);
    CGContextAddPath(ctx, path);
    CGContextClip(ctx);
    CGContextDrawLinearGradient(ctx, g, p0, p1, kCGGradientDrawsBeforeStartLocation | kCGGradientDrawsAfterEndLocation);
    CGContextRestoreGState(ctx);
    CGGradientRelease(g);
}

static void fillPathRadial(CGContextRef ctx, CGPathRef path, CGColorSpaceRef cs,
                           const CGFloat *comps, const CGFloat *locs, size_t count,
                           CGPoint center, CGFloat startR, CGFloat endR) {
    CGGradientRef g = CGGradientCreateWithColorComponents(cs, comps, locs, count);
    CGContextSaveGState(ctx);
    CGContextAddPath(ctx, path);
    CGContextClip(ctx);
    CGContextDrawRadialGradient(ctx, g, center, startR, center, endR, 0);
    CGContextRestoreGState(ctx);
    CGGradientRelease(g);
}

// 以渐变描边路径（先 ReplacePathWithStrokedPath 再裁剪填充）
static void strokePathLinear(CGContextRef ctx, CGPathRef path, CGColorSpaceRef cs,
                             const CGFloat *comps, const CGFloat *locs, size_t count,
                             CGPoint p0, CGPoint p1, CGFloat lineWidth, CGLineCap cap, CGLineJoin join) {
    CGGradientRef g = CGGradientCreateWithColorComponents(cs, comps, locs, count);
    CGContextSaveGState(ctx);
    CGContextAddPath(ctx, path);
    CGContextSetLineWidth(ctx, lineWidth);
    CGContextSetLineCap(ctx, cap);
    CGContextSetLineJoin(ctx, join);
    CGContextReplacePathWithStrokedPath(ctx);
    CGContextClip(ctx);
    CGContextDrawLinearGradient(ctx, g, p0, p1, kCGGradientDrawsBeforeStartLocation | kCGGradientDrawsAfterEndLocation);
    CGContextRestoreGState(ctx);
    CGGradientRelease(g);
}

static void setShadow(CGContextRef ctx, CGFloat dy, CGFloat blur, CGFloat r, CGFloat g, CGFloat b, CGFloat a) {
    CGColorRef c = CGColorCreateGenericRGB(r, g, b, a);
    CGContextSetShadowWithColor(ctx, CGSizeMake(0, dy), blur, c);
    CGColorRelease(c);
}

static CGImageRef renderIcon(int px) {
    const CGFloat S = (CGFloat)px;
    const CGFloat k = S / kCanvas;   // 缩放因子
    const BOOL tiny = (px <= 20);    // 16px：极简版（只留箭头，粗描边，无阴影光晕）
    const BOOL mid  = (px > 20 && px <= 64); // 32/64px：精简版（无辉光，小圆点/小方块提亮）
    const BOOL rich = (px > 64);     // 128px 以上：完整版

    CGColorSpaceRef cs = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef ctx = CGBitmapContextCreate(NULL, (size_t)px, (size_t)px, 8, 0, cs, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGContextScaleCTM(ctx, k, k);
    CGContextSetShouldAntialias(ctx, true);
    CGContextSetInterpolationQuality(ctx, kCGInterpolationHigh);

    CGRect body = CGRectMake(100, 100, 824, 824);
    CGPathRef shape = squirclePath(body, 5.0);

    // ---------- 1. 机身底色（渐变 + 外投影） ----------
    {
        const CGFloat bg[] = {
            0.196, 0.282, 0.859, 1.0,   // #3248DB 顶部宝蓝
            0.086, 0.121, 0.408, 1.0,   // #161F68 中部靛蓝
            0.027, 0.039, 0.141, 1.0,   // #070A24 底部近黑蓝
        };
        const CGFloat locs[] = { 0.0, 0.48, 1.0 };
        CGContextSaveGState(ctx);
        if (rich) setShadow(ctx, -20, 42, 0, 0, 0, 0.48);
        else if (mid) setShadow(ctx, -12, 24, 0, 0, 0, 0.42);
        fillPathLinear(ctx, shape, cs, bg, locs, 3, CGPointMake(150, 930), CGPointMake(880, 100));
        CGContextRestoreGState(ctx);
    }

    // ---------- 2. 机身内部：光晕、高光、描边 ----------
    CGContextSaveGState(ctx);
    CGContextAddPath(ctx, shape);
    CGContextClip(ctx);

    // 中央蓝色光晕（托起箭头）
    {
        const CGFloat glow[] = {
            0.420, 0.620, 1.0, rich ? 0.40 : (mid ? 0.28 : 0.18),
            0.420, 0.620, 1.0, rich ? 0.11 : (mid ? 0.08 : 0.05),
            0.420, 0.620, 1.0, 0.0,
        };
        const CGFloat locs[] = { 0.0, 0.55, 1.0 };
        fillPathRadial(ctx, shape, cs, glow, locs, 3, CGPointMake(tiny ? 512 : 430, 512), 0, 470);
    }

    // 顶部柔和高光
    {
        const CGFloat a = rich ? 0.15 : (mid ? 0.09 : 0.06);
        const CGFloat spec[] = { 1.0, 1.0, 1.0, a, 1.0, 1.0, 1.0, 0.0 };
        const CGFloat locs[] = { 0.0, 1.0 };
        fillPathLinear(ctx, shape, cs, spec, locs, 2, CGPointMake(512, 924), CGPointMake(512, 660));
    }

    // 内描边：上亮下暗，形成玻璃质感（小尺寸按比例加粗，保证可见）
    {
        const CGFloat border[] = {
            1.0, 1.0, 1.0, rich ? 0.62 : 0.60,
            1.0, 1.0, 1.0, 0.16,
            1.0, 1.0, 1.0, 0.05,
        };
        const CGFloat locs[] = { 0.0, 0.45, 1.0 };
        CGFloat lw = 14.0;
        if (!rich) lw = fmax(lw, kCanvas * 1.3 / S);
        strokePathLinear(ctx, shape, cs, border, locs, 3, CGPointMake(512, 924), CGPointMake(512, 100), lw, kCGLineCapRound, kCGLineJoinRound);
    }
    CGContextRestoreGState(ctx);

    // ---------- 3. 主体图形：‹ 箭头 + 三个渐隐小图标 ----------
    CGPoint apex, armTop, armBot;
    CGFloat chevW;
    if (tiny) {
        // 16px 极简版：只留一枚居中的粗箭头（约 2px 笔画），保证最小尺寸下轮廓清晰
        apex = (CGPoint){ 414, 512 };
        armTop = (CGPoint){ 628, 512 + 174 };
        armBot = (CGPoint){ 628, 512 - 174 };
        chevW = 128;
    } else {
        apex = (CGPoint){ 282, 512 };
        armTop = (CGPoint){ 454, 678 };
        armBot = (CGPoint){ 454, 346 };
        chevW = 74;
    }

    CGMutablePathRef chev = CGPathCreateMutable();
    CGPathMoveToPoint(chev, NULL, armTop.x, armTop.y);
    CGPathAddLineToPoint(chev, NULL, apex.x, apex.y);
    CGPathAddLineToPoint(chev, NULL, armBot.x, armBot.y);

    // 箭头辉光（仅完整版）
    if (rich) {
        CGContextSaveGState(ctx);
        setShadow(ctx, 0, 48, 0.48, 0.66, 1.0, 0.80);
        CGContextAddPath(ctx, chev);
        CGContextSetLineWidth(ctx, chevW);
        CGContextSetLineCap(ctx, kCGLineCapRound);
        CGContextSetLineJoin(ctx, kCGLineJoinRound);
        CGContextSetRGBStrokeColor(ctx, 0.48, 0.66, 1.0, 0.9);
        CGContextStrokePath(ctx);
        CGContextRestoreGState(ctx);
    }

    // 箭头投影（完整版 / 精简版）
    if (rich || mid) {
        CGContextSaveGState(ctx);
        if (rich) setShadow(ctx, -12, 20, 0.0, 0.02, 0.12, 0.42);
        else setShadow(ctx, -8, 12, 0.0, 0.02, 0.12, 0.38);
        CGContextAddPath(ctx, chev);
        CGContextSetLineWidth(ctx, chevW);
        CGContextSetLineCap(ctx, kCGLineCapRound);
        CGContextSetLineJoin(ctx, kCGLineJoinRound);
        CGContextSetRGBStrokeColor(ctx, 1, 1, 1, 1);
        CGContextStrokePath(ctx);
        CGContextRestoreGState(ctx);
    }

    // 箭头本体（白 → 淡蓝白渐变）
    {
        const CGFloat fg[] = { 1.0, 1.0, 1.0, 1.0, 0.855, 0.902, 1.0, 1.0 };
        const CGFloat locs[] = { 0.0, 1.0 };
        CGFloat y0 = tiny ? 512 + 238 : 715;
        CGFloat y1 = tiny ? 512 - 238 : 310;
        strokePathLinear(ctx, chev, cs, fg, locs, 2, CGPointMake(0, y0), CGPointMake(0, y1), chevW, kCGLineCapRound, kCGLineJoinRound);
    }
    CGPathRelease(chev);

    // 小图标（方块=菜单栏图标，或 ICON_STYLE=round 用圆点）：由近及远渐小、渐淡
    if (!tiny) {
        const char *st = getenv("ICON_STYLE");
        const BOOL roundStyle = (st && strcmp(st, "round") == 0);
        const CGFloat dotX[3] = { 582, 676, 762 };
        const CGFloat dotHalf[3] = { rich ? 35 : 40, rich ? 31 : 36, rich ? 27 : 32 };
        const CGFloat dotA[3] = { 0.97, rich ? 0.64 : 0.74, rich ? 0.36 : 0.52 };

        for (int i = 0; i < 3; i++) {
            CGFloat h = dotHalf[i];
            CGRect dr = CGRectMake(dotX[i] - h, 512 - h, h * 2, h * 2);
            CGPathRef dp;
            if (roundStyle) {
                dp = CGPathCreateWithEllipseInRect(dr, NULL);
            } else {
                dp = CGPathCreateWithRoundedRect(dr, h * 0.62, h * 0.62, NULL);
            }
            if (rich) {
                CGContextSaveGState(ctx);
                setShadow(ctx, -8, 14, 0.0, 0.02, 0.12, 0.35);
                CGContextSetRGBFillColor(ctx, 1, 1, 1, dotA[i]);
                CGContextAddPath(ctx, dp);
                CGContextFillPath(ctx);
                CGContextRestoreGState(ctx);
            }
            const CGFloat c0[] = { 1.0, 1.0, 1.0, dotA[i], 0.82, 0.89, 1.0, dotA[i] };
            const CGFloat locs[] = { 0.0, 1.0 };
            fillPathLinear(ctx, dp, cs, c0, locs, 2, CGPointMake(0, 512 + h), CGPointMake(0, 512 - h));
            CGPathRelease(dp);
        }
    }

    CGImageRef img = CGBitmapContextCreateImage(ctx);
    CGContextRelease(ctx);
    CGPathRelease(shape);
    CGColorSpaceRelease(cs);
    return img;
}

static BOOL writePNG(CGImageRef img, NSString *path) {
    NSURL *url = [NSURL fileURLWithPath:path];
    CGImageDestinationRef dst = CGImageDestinationCreateWithURL((__bridge CFURLRef)url, CFSTR("public.png"), 1, NULL);
    if (!dst) return NO;
    CGImageDestinationAddImage(dst, img, NULL);
    BOOL ok = CGImageDestinationFinalize(dst);
    CFRelease(dst);
    return ok;
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        NSString *outDir = (argc > 1) ? [NSString stringWithUTF8String:argv[1]] : @".";
        NSString *iconSet = [outDir stringByAppendingPathComponent:@"AppIcon.iconset"];
        NSFileManager *fm = [NSFileManager defaultManager];
        [fm removeItemAtPath:iconSet error:NULL];
        [fm createDirectoryAtPath:iconSet withIntermediateDirectories:YES attributes:nil error:NULL];

        NSArray *specs = @[
            @[@16, @"icon_16x16.png"], @[@32, @"icon_16x16@2x.png"],
            @[@32, @"icon_32x32.png"], @[@64, @"icon_32x32@2x.png"],
            @[@128, @"icon_128x128.png"], @[@256, @"icon_128x128@2x.png"],
            @[@256, @"icon_256x256.png"], @[@512, @"icon_256x256@2x.png"],
            @[@512, @"icon_512x512.png"], @[@1024, @"icon_512x512@2x.png"],
        ];
        for (NSArray *s in specs) {
            int px = [s[0] intValue];
            NSString *name = s[1];
            CGImageRef img = renderIcon(px);
            NSString *p = [iconSet stringByAppendingPathComponent:name];
            if (!writePNG(img, p)) { fprintf(stderr, "write failed: %s\n", p.UTF8String); return 1; }
            CGImageRelease(img);
        }
        // 预览图：1024 原图
        const char *st = getenv("ICON_STYLE");
        BOOL rnd = (st && strcmp(st, "round") == 0);
        CGImageRef big = renderIcon(1024);
        writePNG(big, [outDir stringByAppendingPathComponent:(rnd ? @"preview_1024_round.png" : @"preview_1024.png")]);
        CGImageRelease(big);
        printf("iconset written: %s\n", iconSet.UTF8String);
    }
    return 0;
}

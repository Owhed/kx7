// Host tests only: the part of Core Graphics that KXLottie draws with, on cairo, so that frames of animated
// stickers can be rendered to PNG on Linux and looked at.
#ifndef KX_HOST_COREGRAPHICS_H
#define KX_HOST_COREGRAPHICS_H
#include <cairo/cairo.h>
#include <math.h>
#include <stdbool.h>
#include <stdlib.h>
#include <string.h>

// GNUstep's CoreFoundation already has the geometry types
#include <CoreFoundation/CFCGTypes.h>
#ifndef CF_RETURNS_RETAINED
#define CF_RETURNS_RETAINED
#endif
#define CGPointZero CGPointMake(0, 0)
static inline CGPoint KXHostPointMake(CGFloat x, CGFloat y) { CGPoint p = {x, y}; return p; }
#define CGPointMake KXHostPointMake
static inline CGSize KXHostSizeMake(CGFloat w, CGFloat h) { CGSize s = {w, h}; return s; }
#define CGSizeMake KXHostSizeMake
static inline CGRect KXHostRectMake(CGFloat x, CGFloat y, CGFloat w, CGFloat h) { CGRect r = {{x, y}, {w, h}}; return r; }
#define CGRectMake KXHostRectMake
static inline CGAffineTransform CGAffineTransformMake(CGFloat a, CGFloat b, CGFloat c, CGFloat d, CGFloat tx, CGFloat ty) { CGAffineTransform t = {a, b, c, d, tx, ty}; return t; }
static inline CGAffineTransform CGAffineTransformMakeTranslation(CGFloat x, CGFloat y) { return CGAffineTransformMake(1, 0, 0, 1, x, y); }
static inline CGAffineTransform CGAffineTransformMakeScale(CGFloat x, CGFloat y) { return CGAffineTransformMake(x, 0, 0, y, 0, 0); }
static inline CGAffineTransform CGAffineTransformMakeRotation(CGFloat a) { return CGAffineTransformMake(cos(a), sin(a), -sin(a), cos(a), 0, 0); }
static inline CGAffineTransform CGAffineTransformConcat(CGAffineTransform t1, CGAffineTransform t2) {
    return CGAffineTransformMake(t1.a * t2.a + t1.b * t2.c, t1.a * t2.b + t1.b * t2.d, t1.c * t2.a + t1.d * t2.c, t1.c * t2.b + t1.d * t2.d,
                                 t1.tx * t2.a + t1.ty * t2.c + t2.tx, t1.tx * t2.b + t1.ty * t2.d + t2.ty);
}
static inline CGPoint CGPointApplyAffineTransform(CGPoint p, CGAffineTransform t) { return CGPointMake(t.a * p.x + t.c * p.y + t.tx, t.b * p.x + t.d * p.y + t.ty); }

// paths: recorded, replayed onto cairo
typedef struct { int op; CGPoint p[3]; } KXHostPathOp; // 0 move, 1 curve, 2 close
typedef struct KXHostPath { KXHostPathOp *ops; int count, cap; } *CGMutablePathRef;
typedef const struct KXHostPath *CGPathRef;
static inline CGMutablePathRef CGPathCreateMutable(void) { return (CGMutablePathRef)calloc(1, sizeof(struct KXHostPath)); }
static inline void KXHostPathAdd(CGMutablePathRef path, int op, CGPoint a, CGPoint b, CGPoint c) {
    if (path->count == path->cap) { path->cap = path->cap * 2 + 16; path->ops = (KXHostPathOp *)realloc(path->ops, sizeof(KXHostPathOp) * path->cap); }
    KXHostPathOp o = {op, {a, b, c}}; path->ops[path->count++] = o;
}
static inline void CGPathMoveToPoint(CGMutablePathRef p, const CGAffineTransform *m, CGFloat x, CGFloat y) { (void)m; KXHostPathAdd(p, 0, CGPointMake(x, y), CGPointZero, CGPointZero); }
static inline void CGPathAddCurveToPoint(CGMutablePathRef p, const CGAffineTransform *m, CGFloat a, CGFloat b, CGFloat c, CGFloat d, CGFloat x, CGFloat y) { (void)m; KXHostPathAdd(p, 1, CGPointMake(a, b), CGPointMake(c, d), CGPointMake(x, y)); }
static inline void CGPathCloseSubpath(CGMutablePathRef p) { KXHostPathAdd(p, 2, CGPointZero, CGPointZero, CGPointZero); }
static inline void CGPathAddPath(CGMutablePathRef p, const CGAffineTransform *m, CGPathRef other) { (void)m; for (int i = 0; i < other->count; i++) KXHostPathAdd(p, other->ops[i].op, other->ops[i].p[0], other->ops[i].p[1], other->ops[i].p[2]); }
static inline CGPathRef CGPathCreateWithRect(CGRect r, const CGAffineTransform *m) {
    CGMutablePathRef p = CGPathCreateMutable();
    CGPoint c[4] = {r.origin, CGPointMake(r.origin.x + r.size.width, r.origin.y), CGPointMake(r.origin.x + r.size.width, r.origin.y + r.size.height), CGPointMake(r.origin.x, r.origin.y + r.size.height)};
    for (int i = 0; i < 4; i++) { CGPoint q = m ? CGPointApplyAffineTransform(c[i], *m) : c[i]; if (i == 0) KXHostPathAdd(p, 0, q, q, q); else KXHostPathAdd(p, 1, q, q, q); }
    CGPathCloseSubpath(p);
    return p;
}
static inline void CGPathRelease(CGPathRef p) { if (p) { free(((CGMutablePathRef)p)->ops); free((void *)p); } }

// colour spaces and gradients
typedef void *CGColorSpaceRef;
static inline CGColorSpaceRef CGColorSpaceCreateDeviceRGB(void) { return (CGColorSpaceRef)1; }
static inline void CGColorSpaceRelease(CGColorSpaceRef s) { (void)s; }
typedef struct KXHostGradient { int count; CGFloat comps[64 * 4]; CGFloat locs[64]; } *CGGradientRef;
static inline CGGradientRef CGGradientCreateWithColorComponents(CGColorSpaceRef s, const CGFloat *comps, const CGFloat *locs, size_t count) {
    (void)s; CGGradientRef g = (CGGradientRef)calloc(1, sizeof(struct KXHostGradient)); g->count = (int)count;
    memcpy(g->comps, comps, sizeof(CGFloat) * 4 * count); memcpy(g->locs, locs, sizeof(CGFloat) * count); return g;
}
static inline void CGGradientRelease(CGGradientRef g) { free(g); }
typedef unsigned int CGGradientDrawingOptions;
enum { kCGGradientDrawsBeforeStartLocation = 1, kCGGradientDrawsAfterEndLocation = 2 };

// contexts and images
enum { kCGLineCapButt, kCGLineCapRound, kCGLineCapSquare };
enum { kCGLineJoinMiter, kCGLineJoinRound, kCGLineJoinBevel };
typedef int CGLineCap, CGLineJoin;
enum { kCGImageAlphaPremultipliedFirst = 2, kCGImageAlphaNoneSkipFirst = 6, kCGBitmapByteOrder32Little = 2 << 12 };
enum { kCGInterpolationLow = 2 };
typedef struct KXHostContext { cairo_surface_t *surface; cairo_t *cr; int strokeClip; CGMutablePathRef pending; double pendingMatrix[6]; } *CGContextRef;
typedef struct KXHostImage { cairo_surface_t *surface; } *CGImageRef;

static inline CGContextRef CGBitmapContextCreate(void *data, size_t w, size_t h, size_t bits, size_t row, CGColorSpaceRef s, unsigned int info) {
    (void)data; (void)bits; (void)row; (void)s; (void)info;
    CGContextRef c = (CGContextRef)calloc(1, sizeof(struct KXHostContext));
    c->surface = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, (int)w, (int)h);
    c->cr = cairo_create(c->surface);
    // Core Graphics puts the origin at the bottom left
    cairo_translate(c->cr, 0, (double)h);
    cairo_scale(c->cr, 1, -1);
    return c;
}
static inline void CGContextRelease(CGContextRef c) { cairo_destroy(c->cr); cairo_surface_destroy(c->surface); free(c); }
static inline CGImageRef CGBitmapContextCreateImage(CGContextRef c) {
    cairo_surface_flush(c->surface);
    CGImageRef image = (CGImageRef)calloc(1, sizeof(struct KXHostImage));
    int w = cairo_image_surface_get_width(c->surface), h = cairo_image_surface_get_height(c->surface);
    image->surface = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, w, h);
    cairo_t *cr = cairo_create(image->surface); cairo_set_source_surface(cr, c->surface, 0, 0); cairo_paint(cr); cairo_destroy(cr);
    return image;
}
static inline void CGImageRelease(CGImageRef i) { if (i) { cairo_surface_destroy(i->surface); free(i); } }
static inline void CGContextSetAllowsAntialiasing(CGContextRef c, bool v) { (void)c; (void)v; }
static inline void CGContextSetShouldAntialias(CGContextRef c, bool v) { (void)c; (void)v; }
static inline void CGContextSetInterpolationQuality(CGContextRef c, int q) { (void)c; (void)q; }
static inline void CGContextTranslateCTM(CGContextRef c, CGFloat x, CGFloat y) { cairo_translate(c->cr, x, y); }
static inline void CGContextScaleCTM(CGContextRef c, CGFloat x, CGFloat y) { cairo_scale(c->cr, x, y); }
static inline void CGContextConcatCTM(CGContextRef c, CGAffineTransform t) { cairo_matrix_t m; cairo_matrix_init(&m, t.a, t.b, t.c, t.d, t.tx, t.ty); cairo_transform(c->cr, &m); }
static inline void CGContextSaveGState(CGContextRef c) { cairo_save(c->cr); }
static inline void CGContextRestoreGState(CGContextRef c) { cairo_restore(c->cr); c->strokeClip = 0; }
static inline void CGContextSetRGBFillColor(CGContextRef c, CGFloat r, CGFloat g, CGFloat b, CGFloat a) { cairo_set_source_rgba(c->cr, r, g, b, a); }
static inline void CGContextSetRGBStrokeColor(CGContextRef c, CGFloat r, CGFloat g, CGFloat b, CGFloat a) { cairo_set_source_rgba(c->cr, r, g, b, a); }
static inline void CGContextAddPath(CGContextRef c, CGPathRef p) {
    for (int i = 0; i < p->count; i++) {
        const KXHostPathOp *o = &p->ops[i];
        if (o->op == 0) cairo_move_to(c->cr, o->p[0].x, o->p[0].y);
        else if (o->op == 1) cairo_curve_to(c->cr, o->p[0].x, o->p[0].y, o->p[1].x, o->p[1].y, o->p[2].x, o->p[2].y);
        else cairo_close_path(c->cr);
    }
}
static inline void CGContextFillPath(CGContextRef c) { cairo_set_fill_rule(c->cr, CAIRO_FILL_RULE_WINDING); cairo_fill(c->cr); }
static inline void CGContextEOFillPath(CGContextRef c) { cairo_set_fill_rule(c->cr, CAIRO_FILL_RULE_EVEN_ODD); cairo_fill(c->cr); }
static inline void CGContextStrokePath(CGContextRef c) { cairo_stroke(c->cr); }
static inline void CGContextReplacePathWithStrokedPath(CGContextRef c) { c->strokeClip = 1; }
static inline void CGContextClip(CGContextRef c) {
    if (c->strokeClip) { c->pending = (CGMutablePathRef)cairo_copy_path(c->cr); cairo_new_path(c->cr); return; }
    cairo_set_fill_rule(c->cr, CAIRO_FILL_RULE_WINDING); cairo_clip(c->cr);
}
static inline void CGContextEOClip(CGContextRef c) { cairo_set_fill_rule(c->cr, CAIRO_FILL_RULE_EVEN_ODD); cairo_clip(c->cr); }
static inline void CGContextSetLineWidth(CGContextRef c, CGFloat w) { cairo_set_line_width(c->cr, w); }
static inline void CGContextSetLineCap(CGContextRef c, int cap) { cairo_set_line_cap(c->cr, cap == kCGLineCapRound ? CAIRO_LINE_CAP_ROUND : (cap == kCGLineCapSquare ? CAIRO_LINE_CAP_SQUARE : CAIRO_LINE_CAP_BUTT)); }
static inline void CGContextSetLineJoin(CGContextRef c, int j) { cairo_set_line_join(c->cr, j == kCGLineJoinRound ? CAIRO_LINE_JOIN_ROUND : (j == kCGLineJoinBevel ? CAIRO_LINE_JOIN_BEVEL : CAIRO_LINE_JOIN_MITER)); }
static inline void CGContextSetMiterLimit(CGContextRef c, CGFloat m) { cairo_set_miter_limit(c->cr, m); }
static inline void CGContextSetLineDash(CGContextRef c, CGFloat phase, const CGFloat *lengths, size_t count) { cairo_set_dash(c->cr, lengths, (int)count, phase); }
static inline void CGContextFillRect(CGContextRef c, CGRect r) { cairo_rectangle(c->cr, r.origin.x, r.origin.y, r.size.width, r.size.height); cairo_fill(c->cr); }
static inline void KXHostDrawPattern(CGContextRef c, cairo_pattern_t *pattern, CGGradientRef g) {
    for (int i = 0; i < g->count; i++) cairo_pattern_add_color_stop_rgba(pattern, g->locs[i], g->comps[i * 4], g->comps[i * 4 + 1], g->comps[i * 4 + 2], g->comps[i * 4 + 3]);
    cairo_pattern_set_extend(pattern, CAIRO_EXTEND_PAD);
    cairo_set_source(c->cr, pattern);
    if (c->strokeClip && c->pending) { cairo_append_path(c->cr, (cairo_path_t *)c->pending); cairo_stroke(c->cr); cairo_path_destroy((cairo_path_t *)c->pending); c->pending = NULL; c->strokeClip = 0; }
    else cairo_paint(c->cr);
    cairo_pattern_destroy(pattern);
}
static inline void CGContextDrawLinearGradient(CGContextRef c, CGGradientRef g, CGPoint s, CGPoint e, CGGradientDrawingOptions o) { (void)o; KXHostDrawPattern(c, cairo_pattern_create_linear(s.x, s.y, e.x, e.y), g); }
static inline void CGContextDrawRadialGradient(CGContextRef c, CGGradientRef g, CGPoint s, CGFloat r0, CGPoint e, CGFloat r1, CGGradientDrawingOptions o) { (void)o; KXHostDrawPattern(c, cairo_pattern_create_radial(s.x, s.y, r0, e.x, e.y, r1), g); }
static inline void KXHostWritePNG(CGImageRef image, const char *path) { cairo_surface_write_to_png(image->surface, path); }
#endif

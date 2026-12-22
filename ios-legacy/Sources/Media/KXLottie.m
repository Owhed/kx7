#import "KXLottie.h"

#import <MtProtoKit/MTGzip.h>

// ---------------------------------------------------------------------------------------------------------------
// Animated values

typedef struct {
    double t;
    float s[4];
    float e[4];
    bool hasEnd;
    bool hold;
    float ox, oy, ix, iy;     // easing: out tangent of this key, in tangent of the next
    float to[2], ti[2];       // spatial tangents (positions)
    bool spatial;
} KXLKey;

static float KXLNumber(id value, float fallback) {
    if ([value isKindOfClass:[NSNumber class]]) {
        return [value floatValue];
    }
    if ([value isKindOfClass:[NSArray class]] && [value count] > 0 && [[value objectAtIndex:0] isKindOfClass:[NSNumber class]]) {
        return [[value objectAtIndex:0] floatValue];
    }
    return fallback;
}

static int KXLInt(id value) {
    return (int)KXLNumber(value, 0);
}

static double KXLDouble(id value) {
    return (double)KXLNumber(value, 0);
}

static bool KXLBool(id value) {
    return KXLNumber(value, 0) != 0;
}

static int KXLFillArray(id value, float *out, int max) {
    if ([value isKindOfClass:[NSNumber class]]) {
        out[0] = [value floatValue];
        return 1;
    }
    if (![value isKindOfClass:[NSArray class]]) {
        return 0;
    }
    int n = 0;
    for (id item in value) {
        if (n >= max) {
            break;
        }
        if ([item isKindOfClass:[NSNumber class]]) {
            out[n++] = [item floatValue];
        }
    }
    return n;
}

// solves the CSS-style cubic bezier easing (0,0) (x1,y1) (x2,y2) (1,1) for x = p
static float KXLEase(float p, float x1, float y1, float x2, float y2) {
    if (p <= 0) {
        return 0;
    }
    if (p >= 1) {
        return 1;
    }
    if (fabsf(x1 - y1) < 1e-4f && fabsf(x2 - y2) < 1e-4f) {
        return p;
    }
    float lo = 0, hi = 1, u = p;
    for (int i = 0; i < 18; i++) {
        float inv = 1 - u;
        float x = 3 * inv * inv * u * x1 + 3 * inv * u * u * x2 + u * u * u;
        if (fabsf(x - p) < 1e-4f) {
            break;
        }
        if (x < p) {
            lo = u;
        } else {
            hi = u;
        }
        u = (lo + hi) / 2;
    }
    float inv = 1 - u;
    return 3 * inv * inv * u * y1 + 3 * inv * u * u * y2 + u * u * u;
}

@interface KXLValue : NSObject {
@public
    int _dim;
    float _static[4];
    KXLKey *_keys;
    int _count;
}
+ (instancetype)valueWithJSON:(id)json dim:(int)dim fallback:(float)fallback;
- (void)valueAt:(double)frame out:(float *)out;
- (float)floatAt:(double)frame;
@end

@implementation KXLValue

+ (instancetype)valueWithJSON:(id)json dim:(int)dim fallback:(float)fallback {
    KXLValue *value = [[KXLValue alloc] init];
    value->_dim = dim;
    for (int i = 0; i < 4; i++) {
        value->_static[i] = fallback;
    }
    if (![json isKindOfClass:[NSDictionary class]]) {
        return value;
    }
    id k = json[@"k"];
    bool animated = KXLInt(json[@"a"]) == 1;
    if (!animated && [k isKindOfClass:[NSArray class]] && [k count] > 0 && [[k objectAtIndex:0] isKindOfClass:[NSDictionary class]] && [k objectAtIndex:0][@"t"] != nil) {
        animated = true; // some exporters omit "a"
    }
    if (!animated) {
        KXLFillArray(k, value->_static, 4);
        return value;
    }
    NSArray *keys = k;
    value->_count = (int)keys.count;
    value->_keys = calloc(MAX(1, keys.count), sizeof(KXLKey));
    for (NSUInteger index = 0; index < keys.count; index++) {
        NSDictionary *key = keys[index];
        KXLKey *out = &value->_keys[index];
        out->t = KXLDouble(key[@"t"]);
        for (int i = 0; i < 4; i++) {
            out->s[i] = fallback;
            out->e[i] = fallback;
        }
        if (key[@"s"] != nil) {
            KXLFillArray(key[@"s"], out->s, 4);
        } else if (index > 0) {
            memcpy(out->s, value->_keys[index - 1].hasEnd ? value->_keys[index - 1].e : value->_keys[index - 1].s, sizeof(out->s));
        }
        if (key[@"e"] != nil) {
            out->hasEnd = KXLFillArray(key[@"e"], out->e, 4) > 0;
        }
        out->hold = KXLInt(key[@"h"]) == 1;
        NSDictionary *o = key[@"o"], *i = key[@"i"];
        out->ox = KXLNumber(o[@"x"], 0);
        out->oy = KXLNumber(o[@"y"], 0);
        out->ix = KXLNumber(i[@"x"], 1);
        out->iy = KXLNumber(i[@"y"], 1);
        if (key[@"to"] != nil && key[@"ti"] != nil) {
            KXLFillArray(key[@"to"], out->to, 2);
            KXLFillArray(key[@"ti"], out->ti, 2);
            out->spatial = fabsf(out->to[0]) + fabsf(out->to[1]) + fabsf(out->ti[0]) + fabsf(out->ti[1]) > 0.001f;
        }
    }
    return value;
}

- (void)dealloc {
    free(_keys);
}

- (void)valueAt:(double)frame out:(float *)out {
    if (_count == 0) {
        memcpy(out, _static, sizeof(float) * 4);
        return;
    }
    KXLKey *first = &_keys[0];
    if (frame <= first->t || _count == 1) {
        memcpy(out, first->s, sizeof(float) * 4);
        return;
    }
    int k = 0;
    while (k + 1 < _count && _keys[k + 1].t <= frame) {
        k++;
    }
    KXLKey *key = &_keys[k];
    if (k == _count - 1) {
        // past the last key: its start value (newer files), or the end of the one before (older files)
        if (k > 0 && _keys[k - 1].hasEnd && fabsf(key->s[0] - _keys[k - 1].e[0]) > 1e9f) {
            memcpy(out, _keys[k - 1].e, sizeof(float) * 4);
        } else {
            memcpy(out, key->s, sizeof(float) * 4);
        }
        return;
    }
    if (key->hold) {
        memcpy(out, key->s, sizeof(float) * 4);
        return;
    }
    KXLKey *next = &_keys[k + 1];
    const float *end = key->hasEnd ? key->e : next->s;
    double span = next->t - key->t;
    float p = span > 0 ? (float)((frame - key->t) / span) : 1;
    float eased = KXLEase(p, key->ox, key->oy, key->ix, key->iy);
    if (key->spatial && _dim >= 2) {
        float u = eased, inv = 1 - u;
        for (int d = 0; d < 2; d++) {
            float p0 = key->s[d], p3 = end[d], p1 = p0 + key->to[d], p2 = p3 + key->ti[d];
            out[d] = inv * inv * inv * p0 + 3 * inv * inv * u * p1 + 3 * inv * u * u * p2 + u * u * u * p3;
        }
        for (int d = 2; d < 4; d++) {
            out[d] = key->s[d] + (end[d] - key->s[d]) * eased;
        }
        return;
    }
    for (int d = 0; d < 4; d++) {
        out[d] = key->s[d] + (end[d] - key->s[d]) * eased;
    }
}

- (float)floatAt:(double)frame {
    float out[4];
    [self valueAt:frame out:out];
    return out[0];
}

@end

// ---------------------------------------------------------------------------------------------------------------
// Bezier shapes

@interface KXLShapeData : NSObject {
@public
    int _count;
    bool _closed;
    CGPoint *_v, *_i, *_o;
}
+ (instancetype)shapeWithJSON:(id)json;
@end

@implementation KXLShapeData

static void KXLReadPoints(NSArray *array, CGPoint *out, int count) {
    for (int n = 0; n < count && n < (int)array.count; n++) {
        NSArray *point = array[n];
        if ([point isKindOfClass:[NSArray class]] && point.count >= 2) {
            out[n] = CGPointMake(KXLNumber(point[0], 0), KXLNumber(point[1], 0));
        }
    }
}

+ (instancetype)shapeWithJSON:(id)json {
    if ([json isKindOfClass:[NSArray class]] && [json count] > 0) {
        json = [json objectAtIndex:0];
    }
    if (![json isKindOfClass:[NSDictionary class]]) {
        return nil;
    }
    KXLShapeData *shape = [[KXLShapeData alloc] init];
    NSArray *v = json[@"v"];
    shape->_count = (int)v.count;
    shape->_closed = KXLBool(json[@"c"]);
    shape->_v = calloc(MAX(1, v.count), sizeof(CGPoint));
    shape->_i = calloc(MAX(1, v.count), sizeof(CGPoint));
    shape->_o = calloc(MAX(1, v.count), sizeof(CGPoint));
    KXLReadPoints(v, shape->_v, shape->_count);
    KXLReadPoints(json[@"i"], shape->_i, shape->_count);
    KXLReadPoints(json[@"o"], shape->_o, shape->_count);
    return shape;
}

- (void)dealloc {
    free(_v);
    free(_i);
    free(_o);
}

@end

typedef struct {
    double t;
    __unsafe_unretained KXLShapeData *s;
    __unsafe_unretained KXLShapeData *e;
    bool hold;
    float ox, oy, ix, iy;
} KXLShapeKey;

@interface KXLShapeValue : NSObject {
@public
    KXLShapeData *_static;
    NSMutableArray *_retained;
    KXLShapeKey *_keys;
    int _count;
}
+ (instancetype)valueWithJSON:(id)json;
@end

@implementation KXLShapeValue

+ (instancetype)valueWithJSON:(id)json {
    KXLShapeValue *value = [[KXLShapeValue alloc] init];
    value->_retained = [[NSMutableArray alloc] init];
    id k = [json isKindOfClass:[NSDictionary class]] ? json[@"k"] : nil;
    bool animated = KXLInt(json[@"a"]) == 1 || ([k isKindOfClass:[NSArray class]] && [k count] > 0 && [[k objectAtIndex:0] isKindOfClass:[NSDictionary class]] && [k objectAtIndex:0][@"t"] != nil);
    if (!animated) {
        value->_static = [KXLShapeData shapeWithJSON:k];
        return value;
    }
    NSArray *keys = k;
    value->_count = (int)keys.count;
    value->_keys = calloc(MAX(1, keys.count), sizeof(KXLShapeKey));
    for (NSUInteger index = 0; index < keys.count; index++) {
        NSDictionary *key = keys[index];
        KXLShapeKey *out = &value->_keys[index];
        out->t = KXLDouble(key[@"t"]);
        KXLShapeData *s = key[@"s"] != nil ? [KXLShapeData shapeWithJSON:key[@"s"]] : (index > 0 ? (value->_keys[index - 1].e ?: value->_keys[index - 1].s) : nil);
        KXLShapeData *e = key[@"e"] != nil ? [KXLShapeData shapeWithJSON:key[@"e"]] : nil;
        if (s != nil) {
            [value->_retained addObject:s];
        }
        if (e != nil) {
            [value->_retained addObject:e];
        }
        out->s = s;
        out->e = e;
        out->hold = KXLInt(key[@"h"]) == 1;
        NSDictionary *o = key[@"o"], *i = key[@"i"];
        out->ox = KXLNumber(o[@"x"], 0);
        out->oy = KXLNumber(o[@"y"], 0);
        out->ix = KXLNumber(i[@"x"], 1);
        out->iy = KXLNumber(i[@"y"], 1);
    }
    return value;
}

- (void)dealloc {
    free(_keys);
}

// fills v/i/o (count points) for the frame; returns the number of points
- (int)shapeAt:(double)frame v:(CGPoint **)v i:(CGPoint **)i o:(CGPoint **)o closed:(bool *)closed buffer:(NSMutableData *)buffer {
    if (_count == 0) {
        if (_static == nil) {
            return 0;
        }
        *v = _static->_v;
        *i = _static->_i;
        *o = _static->_o;
        *closed = _static->_closed;
        return _static->_count;
    }
    int k = 0;
    while (k + 1 < _count && _keys[k + 1].t <= frame) {
        k++;
    }
    KXLShapeKey *key = &_keys[k];
    KXLShapeData *from = key->s;
    if (from == nil) {
        return 0;
    }
    bool last = k == _count - 1;
    if (frame <= _keys[0].t || last || key->hold) {
        if (last && from == nil && k > 0) {
            from = _keys[k - 1].e;
        }
        *v = from->_v;
        *i = from->_i;
        *o = from->_o;
        *closed = from->_closed;
        return from->_count;
    }
    KXLShapeKey *next = &_keys[k + 1];
    KXLShapeData *to = key->e ?: next->s;
    if (to == nil || to->_count != from->_count) {
        *v = from->_v;
        *i = from->_i;
        *o = from->_o;
        *closed = from->_closed;
        return from->_count;
    }
    double span = next->t - key->t;
    float p = span > 0 ? (float)((frame - key->t) / span) : 1;
    float u = KXLEase(p, key->ox, key->oy, key->ix, key->iy);
    int n = from->_count;
    [buffer setLength:sizeof(CGPoint) * n * 3];
    CGPoint *points = buffer.mutableBytes;
    for (int j = 0; j < n; j++) {
        points[j] = CGPointMake(from->_v[j].x + (to->_v[j].x - from->_v[j].x) * u, from->_v[j].y + (to->_v[j].y - from->_v[j].y) * u);
        points[n + j] = CGPointMake(from->_i[j].x + (to->_i[j].x - from->_i[j].x) * u, from->_i[j].y + (to->_i[j].y - from->_i[j].y) * u);
        points[2 * n + j] = CGPointMake(from->_o[j].x + (to->_o[j].x - from->_o[j].x) * u, from->_o[j].y + (to->_o[j].y - from->_o[j].y) * u);
    }
    *v = points;
    *i = points + n;
    *o = points + 2 * n;
    *closed = from->_closed;
    return n;
}

@end

// ---------------------------------------------------------------------------------------------------------------
// Geometry: subpaths of cubic segments in final (pixel) coordinates, so that trim paths can measure them

@interface KXLSubpath : NSObject {
@public
    NSMutableData *_points; // start, then (c1, c2, end) per segment
    bool _closed;
}
@end

@implementation KXLSubpath
- (instancetype)init {
    self = [super init];
    if (self != nil) {
        _points = [[NSMutableData alloc] init];
    }
    return self;
}
- (int)segments {
    return (int)((_points.length / sizeof(CGPoint) - 1) / 3);
}
- (CGPoint *)p {
    return _points.mutableBytes;
}
@end

static void KXLAddPoint(KXLSubpath *path, CGPoint point) {
    [path->_points appendBytes:&point length:sizeof(CGPoint)];
}

static KXLSubpath *KXLSubpathFromBezier(CGPoint *v, CGPoint *in, CGPoint *out, int count, bool closed, CGAffineTransform m) {
    if (count == 0) {
        return nil;
    }
    KXLSubpath *path = [[KXLSubpath alloc] init];
    path->_closed = closed;
    KXLAddPoint(path, CGPointApplyAffineTransform(v[0], m));
    int segments = closed ? count : count - 1;
    for (int j = 0; j < segments; j++) {
        int a = j, b = (j + 1) % count;
        KXLAddPoint(path, CGPointApplyAffineTransform(CGPointMake(v[a].x + out[a].x, v[a].y + out[a].y), m));
        KXLAddPoint(path, CGPointApplyAffineTransform(CGPointMake(v[b].x + in[b].x, v[b].y + in[b].y), m));
        KXLAddPoint(path, CGPointApplyAffineTransform(v[b], m));
    }
    return path;
}

static CGPathRef KXLCreatePath(NSArray *subpaths) CF_RETURNS_RETAINED;
static CGPathRef KXLCreatePath(NSArray *subpaths) {
    CGMutablePathRef path = CGPathCreateMutable();
    for (KXLSubpath *subpath in subpaths) {
        CGPoint *p = [subpath p];
        int segments = [subpath segments];
        CGPathMoveToPoint(path, NULL, p[0].x, p[0].y);
        for (int s = 0; s < segments; s++) {
            CGPoint *c = p + 1 + s * 3;
            CGPathAddCurveToPoint(path, NULL, c[0].x, c[0].y, c[1].x, c[1].y, c[2].x, c[2].y);
        }
        if (subpath->_closed) {
            CGPathCloseSubpath(path);
        }
    }
    return path;
}

static CGPoint KXLCubic(CGPoint a, CGPoint b, CGPoint c, CGPoint d, float u) {
    float inv = 1 - u;
    return CGPointMake(inv * inv * inv * a.x + 3 * inv * inv * u * b.x + 3 * inv * u * u * c.x + u * u * u * d.x,
                       inv * inv * inv * a.y + 3 * inv * inv * u * b.y + 3 * inv * u * u * c.y + u * u * u * d.y);
}

// flattened polyline of a subpath
static NSMutableData *KXLFlatten(KXLSubpath *subpath, float *length) {
    NSMutableData *line = [[NSMutableData alloc] init];
    CGPoint *p = [subpath p];
    int segments = [subpath segments];
    CGPoint last = p[0];
    [line appendBytes:&last length:sizeof(CGPoint)];
    float total = 0;
    for (int s = 0; s < segments; s++) {
        CGPoint a = p[s * 3], b = p[s * 3 + 1], c = p[s * 3 + 2], d = p[s * 3 + 3];
        bool straight = fabsf(b.x - a.x) + fabsf(b.y - a.y) < 0.01f && fabsf(c.x - d.x) + fabsf(c.y - d.y) < 0.01f;
        int steps = straight ? 1 : 10;
        for (int k = 1; k <= steps; k++) {
            CGPoint point = straight ? d : KXLCubic(a, b, c, d, (float)k / steps);
            total += hypotf(point.x - last.x, point.y - last.y);
            last = point;
            [line appendBytes:&point length:sizeof(CGPoint)];
        }
    }
    *length = total;
    return line;
}

// the part of a polyline between distances from and to, as a straight-segment subpath
static KXLSubpath *KXLCutPolyline(NSData *line, float from, float to) {
    const CGPoint *p = line.bytes;
    int n = (int)(line.length / sizeof(CGPoint));
    KXLSubpath *result = [[KXLSubpath alloc] init];
    float walked = 0;
    bool started = false;
    for (int k = 1; k < n; k++) {
        float segment = hypotf(p[k].x - p[k - 1].x, p[k].y - p[k - 1].y);
        float a = walked, b = walked + segment;
        walked = b;
        if (b < from || segment <= 0) {
            continue;
        }
        if (a > to) {
            break;
        }
        float ua = MAX(0, (from - a) / segment), ub = MIN(1, (to - a) / segment);
        CGPoint start = CGPointMake(p[k - 1].x + (p[k].x - p[k - 1].x) * ua, p[k - 1].y + (p[k].y - p[k - 1].y) * ua);
        CGPoint end = CGPointMake(p[k - 1].x + (p[k].x - p[k - 1].x) * ub, p[k - 1].y + (p[k].y - p[k - 1].y) * ub);
        if (!started) {
            KXLAddPoint(result, start);
            started = true;
        }
        CGPoint last = *([result p] + ([result->_points length] / sizeof(CGPoint) - 1));
        KXLAddPoint(result, last);
        KXLAddPoint(result, end);
        KXLAddPoint(result, end);
    }
    return started ? result : nil;
}

static void KXLTrim(NSMutableArray *subpaths, float start, float end, float offset, bool individually) {
    // start/end in 0...1, offset in turns
    if (start > end) {
        float t = start;
        start = end;
        end = t;
    }
    if (end - start >= 0.9999f || subpaths.count == 0) {
        return;
    }
    NSArray *source = [subpaths copy];
    [subpaths removeAllObjects];
    if (end - start <= 0.0001f) {
        return;
    }
    NSMutableArray *lines = [[NSMutableArray alloc] init];
    float *lengths = calloc(source.count, sizeof(float));
    float total = 0;
    for (NSUInteger s = 0; s < source.count; s++) {
        [lines addObject:KXLFlatten(source[s], &lengths[s])];
        total += lengths[s];
    }
    offset = offset - floorf(offset);
    float a = start + offset, b = end + offset;
    if (!individually) {
        // every subpath trimmed on its own
        for (NSUInteger s = 0; s < source.count; s++) {
            float len = lengths[s];
            float ranges[4] = { a * len, MIN(b, 1) * len, 0, b > 1 ? (b - 1) * len : -1 };
            KXLSubpath *first = KXLCutPolyline(lines[s], ranges[0], ranges[1]);
            if (first != nil) {
                [subpaths addObject:first];
            }
            if (ranges[3] > 0) {
                KXLSubpath *second = KXLCutPolyline(lines[s], 0, ranges[3]);
                if (second != nil) {
                    [subpaths addObject:second];
                }
            }
        }
    } else {
        // one length over all subpaths in order
        float from = a * total, to = MIN(b, 1) * total, wrapTo = b > 1 ? (b - 1) * total : -1;
        float offsetSoFar = 0;
        for (NSUInteger s = 0; s < source.count; s++) {
            float len = lengths[s];
            KXLSubpath *piece = KXLCutPolyline(lines[s], from - offsetSoFar, to - offsetSoFar);
            if (piece != nil && to > offsetSoFar && from < offsetSoFar + len) {
                [subpaths addObject:piece];
            }
            if (wrapTo > offsetSoFar) {
                KXLSubpath *wrapped = KXLCutPolyline(lines[s], 0 - offsetSoFar, wrapTo - offsetSoFar);
                if (wrapped != nil) {
                    [subpaths addObject:wrapped];
                }
            }
            offsetSoFar += len;
        }
    }
    free(lengths);
}

// ---------------------------------------------------------------------------------------------------------------
// Transforms

@interface KXLTransform : NSObject {
@public
    KXLValue *_anchor, *_position, *_px, *_py, *_scale, *_rotation, *_opacity, *_skew, *_skewAxis;
    bool _split;
}
+ (instancetype)transformWithJSON:(NSDictionary *)json;
- (CGAffineTransform)matrixAt:(double)frame;
- (float)opacityAt:(double)frame;
@end

@implementation KXLTransform

+ (instancetype)transformWithJSON:(NSDictionary *)json {
    KXLTransform *t = [[KXLTransform alloc] init];
    if (![json isKindOfClass:[NSDictionary class]]) {
        json = @{};
    }
    t->_anchor = [KXLValue valueWithJSON:json[@"a"] dim:3 fallback:0];
    NSDictionary *p = json[@"p"];
    if ([p isKindOfClass:[NSDictionary class]] && KXLBool(p[@"s"])) {
        t->_split = true;
        t->_px = [KXLValue valueWithJSON:p[@"x"] dim:1 fallback:0];
        t->_py = [KXLValue valueWithJSON:p[@"y"] dim:1 fallback:0];
    } else {
        t->_position = [KXLValue valueWithJSON:p dim:3 fallback:0];
    }
    t->_scale = [KXLValue valueWithJSON:json[@"s"] dim:3 fallback:100];
    t->_rotation = [KXLValue valueWithJSON:json[@"r"] ?: json[@"rz"] dim:1 fallback:0];
    t->_opacity = [KXLValue valueWithJSON:json[@"o"] dim:1 fallback:100];
    t->_skew = json[@"sk"] != nil ? [KXLValue valueWithJSON:json[@"sk"] dim:1 fallback:0] : nil;
    t->_skewAxis = json[@"sa"] != nil ? [KXLValue valueWithJSON:json[@"sa"] dim:1 fallback:0] : nil;
    return t;
}

- (CGAffineTransform)matrixAt:(double)frame {
    float a[4], s[4];
    [_anchor valueAt:frame out:a];
    [_scale valueAt:frame out:s];
    float px, py;
    if (_split) {
        px = [_px floatAt:frame];
        py = [_py floatAt:frame];
    } else {
        float p[4];
        [_position valueAt:frame out:p];
        px = p[0];
        py = p[1];
    }
    float rotation = [_rotation floatAt:frame] * (float)M_PI / 180.0f;
    CGAffineTransform m = CGAffineTransformMakeTranslation(-a[0], -a[1]);
    m = CGAffineTransformConcat(m, CGAffineTransformMakeScale(s[0] / 100.0f, s[1] / 100.0f));
    if (_skew != nil) {
        float skew = [_skew floatAt:frame];
        if (fabsf(skew) > 0.01f) {
            float axis = [_skewAxis floatAt:frame] * (float)M_PI / 180.0f;
            CGAffineTransform rotateIn = CGAffineTransformMakeRotation(-axis);
            CGAffineTransform shear = CGAffineTransformMake(1, 0, tanf(-skew * (float)M_PI / 180.0f), 1, 0, 0);
            CGAffineTransform rotateOut = CGAffineTransformMakeRotation(axis);
            m = CGAffineTransformConcat(m, CGAffineTransformConcat(CGAffineTransformConcat(rotateIn, shear), rotateOut));
        }
    }
    m = CGAffineTransformConcat(m, CGAffineTransformMakeRotation(rotation));
    m = CGAffineTransformConcat(m, CGAffineTransformMakeTranslation(px, py));
    return m;
}

- (float)opacityAt:(double)frame {
    return MAX(0, MIN(1, [_opacity floatAt:frame] / 100.0f));
}

@end

// ---------------------------------------------------------------------------------------------------------------
// Gradient colors: a value with any number of components

@interface KXLGradientValue : KXLValue {
@public
    int _n;
    float *_staticMany;
    float **_ks;          // start values per key
    float **_ke;          // end values per key (or NULL)
}
- (int)countAt:(double)frame values:(float *)out max:(int)max;
@end

static float *KXLManyArray(id value, int *count) {
    NSArray *array = [value isKindOfClass:[NSArray class]] ? value : nil;
    if ([value isKindOfClass:[NSNumber class]]) {
        array = @[value];
    }
    float *out = calloc(MAX(1, array.count), sizeof(float));
    int n = 0;
    for (id item in array) {
        if ([item isKindOfClass:[NSNumber class]]) {
            out[n++] = [item floatValue];
        }
    }
    *count = n;
    return out;
}

@implementation KXLGradientValue

+ (instancetype)valueWithJSON:(id)json {
    KXLGradientValue *value = [[KXLGradientValue alloc] init];
    id k = [json isKindOfClass:[NSDictionary class]] ? json[@"k"] : nil;
    bool animated = KXLInt(json[@"a"]) == 1 || ([k isKindOfClass:[NSArray class]] && [k count] > 0 && [[k objectAtIndex:0] isKindOfClass:[NSDictionary class]]);
    if (!animated) {
        value->_staticMany = KXLManyArray(k, &value->_n);
        return value;
    }
    NSArray *keys = k;
    value->_count = (int)keys.count;
    value->_keys = calloc(MAX(1, keys.count), sizeof(KXLKey));
    value->_ks = calloc(MAX(1, keys.count), sizeof(float *));
    value->_ke = calloc(MAX(1, keys.count), sizeof(float *));
    for (NSUInteger index = 0; index < keys.count; index++) {
        NSDictionary *key = keys[index];
        KXLKey *out = &value->_keys[index];
        out->t = KXLDouble(key[@"t"]);
        int n = 0;
        if (key[@"s"] != nil) {
            value->_ks[index] = KXLManyArray(key[@"s"], &n);
            value->_n = MAX(value->_n, n);
        } else if (index > 0) {
            float *previous = value->_ke[index - 1] ?: value->_ks[index - 1];
            value->_ks[index] = calloc(MAX(1, value->_n), sizeof(float));
            if (previous != NULL) {
                memcpy(value->_ks[index], previous, sizeof(float) * value->_n);
            }
        }
        if (key[@"e"] != nil) {
            value->_ke[index] = KXLManyArray(key[@"e"], &n);
            out->hasEnd = true;
        }
        out->hold = KXLInt(key[@"h"]) == 1;
        NSDictionary *o = key[@"o"], *i = key[@"i"];
        out->ox = KXLNumber(o[@"x"], 0);
        out->oy = KXLNumber(o[@"y"], 0);
        out->ix = KXLNumber(i[@"x"], 1);
        out->iy = KXLNumber(i[@"y"], 1);
    }
    return value;
}

- (void)dealloc {
    free(_staticMany);
    for (int i = 0; i < _count; i++) {
        free(_ks[i]);
        free(_ke[i]);
    }
    free(_ks);
    free(_ke);
}

- (int)countAt:(double)frame values:(float *)out max:(int)max {
    int n = MIN(_n, max);
    if (_count == 0) {
        memcpy(out, _staticMany, sizeof(float) * n);
        return n;
    }
    int k = 0;
    while (k + 1 < _count && _keys[k + 1].t <= frame) {
        k++;
    }
    float *from = _ks[k];
    if (from == NULL) {
        return 0;
    }
    if (frame <= _keys[0].t || k == _count - 1 || _keys[k].hold) {
        memcpy(out, from, sizeof(float) * n);
        return n;
    }
    float *to = _ke[k] ?: _ks[k + 1];
    if (to == NULL) {
        memcpy(out, from, sizeof(float) * n);
        return n;
    }
    double span = _keys[k + 1].t - _keys[k].t;
    float p = span > 0 ? (float)((frame - _keys[k].t) / span) : 1;
    float u = KXLEase(p, _keys[k].ox, _keys[k].oy, _keys[k].ix, _keys[k].iy);
    for (int j = 0; j < n; j++) {
        out[j] = from[j] + (to[j] - from[j]) * u;
    }
    return n;
}

@end

// ---------------------------------------------------------------------------------------------------------------
// Shape items

typedef NS_ENUM(int, KXLItemType) {
    KXLItemGroup, KXLItemPath, KXLItemRect, KXLItemEllipse, KXLItemStar,
    KXLItemFill, KXLItemStroke, KXLItemGradientFill, KXLItemGradientStroke, KXLItemTrim, KXLItemOther
};

@interface KXLItem : NSObject {
@public
    KXLItemType _type;
    NSArray *_items;              // group
    KXLTransform *_transform;     // group
    KXLShapeValue *_shape;        // path
    KXLValue *_p, *_s, *_r;       // rect / ellipse / star position, size, roundness or rotation
    KXLValue *_or, *_ir, *_pt;    // star
    int _starType;
    bool _reversed;
    KXLValue *_color, *_opacity, *_width;
    int _cap, _join, _rule;
    float _miter;
    NSMutableArray *_dashes;      // KXLValue: dash, gap, ...
    KXLValue *_dashOffset;
    KXLValue *_start, *_end;      // gradient
    KXLGradientValue *_colors;
    int _gradientType, _colorPoints;
    KXLValue *_trimStart, *_trimEnd, *_trimOffset;
    bool _trimIndividually;
}
+ (instancetype)itemWithJSON:(NSDictionary *)json;
@end

static NSArray *KXLParseItems(NSArray *json) {
    NSMutableArray *items = [[NSMutableArray alloc] init];
    for (NSDictionary *entry in json) {
        if (![entry isKindOfClass:[NSDictionary class]] || KXLBool(entry[@"hd"])) {
            continue;
        }
        KXLItem *item = [KXLItem itemWithJSON:entry];
        if (item != nil) {
            [items addObject:item];
        }
    }
    return items;
}

@implementation KXLItem

+ (instancetype)itemWithJSON:(NSDictionary *)json {
    NSString *ty = json[@"ty"];
    KXLItem *item = [[KXLItem alloc] init];
    item->_reversed = KXLInt(json[@"d"]) == 3;
    if ([ty isEqualToString:@"gr"]) {
        item->_type = KXLItemGroup;
        NSArray *it = json[@"it"];
        NSMutableArray *content = [[NSMutableArray alloc] init];
        for (NSDictionary *child in it) {
            if ([child isKindOfClass:[NSDictionary class]] && [child[@"ty"] isEqualToString:@"tr"]) {
                item->_transform = [KXLTransform transformWithJSON:child];
            } else {
                [content addObject:child];
            }
        }
        item->_items = KXLParseItems(content);
    } else if ([ty isEqualToString:@"sh"]) {
        item->_type = KXLItemPath;
        item->_shape = [KXLShapeValue valueWithJSON:json[@"ks"]];
    } else if ([ty isEqualToString:@"rc"]) {
        item->_type = KXLItemRect;
        item->_p = [KXLValue valueWithJSON:json[@"p"] dim:2 fallback:0];
        item->_s = [KXLValue valueWithJSON:json[@"s"] dim:2 fallback:0];
        item->_r = [KXLValue valueWithJSON:json[@"r"] dim:1 fallback:0];
    } else if ([ty isEqualToString:@"el"]) {
        item->_type = KXLItemEllipse;
        item->_p = [KXLValue valueWithJSON:json[@"p"] dim:2 fallback:0];
        item->_s = [KXLValue valueWithJSON:json[@"s"] dim:2 fallback:0];
    } else if ([ty isEqualToString:@"sr"]) {
        item->_type = KXLItemStar;
        item->_starType = KXLInt(json[@"sy"]);
        item->_p = [KXLValue valueWithJSON:json[@"p"] dim:2 fallback:0];
        item->_r = [KXLValue valueWithJSON:json[@"r"] dim:1 fallback:0];
        item->_or = [KXLValue valueWithJSON:json[@"or"] dim:1 fallback:0];
        item->_ir = [KXLValue valueWithJSON:json[@"ir"] dim:1 fallback:0];
        item->_pt = [KXLValue valueWithJSON:json[@"pt"] dim:1 fallback:5];
    } else if ([ty isEqualToString:@"fl"] || [ty isEqualToString:@"st"]) {
        item->_type = [ty isEqualToString:@"fl"] ? KXLItemFill : KXLItemStroke;
        item->_color = [KXLValue valueWithJSON:json[@"c"] dim:4 fallback:1];
        item->_opacity = [KXLValue valueWithJSON:json[@"o"] dim:1 fallback:100];
    } else if ([ty isEqualToString:@"gf"] || [ty isEqualToString:@"gs"]) {
        item->_type = [ty isEqualToString:@"gf"] ? KXLItemGradientFill : KXLItemGradientStroke;
        item->_opacity = [KXLValue valueWithJSON:json[@"o"] dim:1 fallback:100];
        item->_start = [KXLValue valueWithJSON:json[@"s"] dim:2 fallback:0];
        item->_end = [KXLValue valueWithJSON:json[@"e"] dim:2 fallback:0];
        item->_gradientType = KXLInt(json[@"t"]);
        NSDictionary *g = json[@"g"];
        item->_colorPoints = KXLInt(g[@"p"]);
        item->_colors = [KXLGradientValue valueWithJSON:g[@"k"]];
    } else if ([ty isEqualToString:@"tm"]) {
        item->_type = KXLItemTrim;
        item->_trimStart = [KXLValue valueWithJSON:json[@"s"] dim:1 fallback:0];
        item->_trimEnd = [KXLValue valueWithJSON:json[@"e"] dim:1 fallback:100];
        item->_trimOffset = [KXLValue valueWithJSON:json[@"o"] dim:1 fallback:0];
        item->_trimIndividually = KXLInt(json[@"m"]) == 2;
    } else {
        return nil;
    }
    if (item->_type == KXLItemStroke || item->_type == KXLItemGradientStroke) {
        item->_width = [KXLValue valueWithJSON:json[@"w"] dim:1 fallback:1];
        item->_cap = KXLInt(json[@"lc"]);
        item->_join = KXLInt(json[@"lj"]);
        item->_miter = json[@"ml"] != nil ? (float)KXLDouble(json[@"ml"]) : 4;
        for (NSDictionary *dash in json[@"d"]) {
            NSString *n = dash[@"n"];
            if ([n isEqualToString:@"o"]) {
                item->_dashOffset = [KXLValue valueWithJSON:dash[@"v"] dim:1 fallback:0];
            } else {
                if (item->_dashes == nil) {
                    item->_dashes = [[NSMutableArray alloc] init];
                }
                [item->_dashes addObject:[KXLValue valueWithJSON:dash[@"v"] dim:1 fallback:0]];
            }
        }
    }
    if (item->_type == KXLItemFill || item->_type == KXLItemGradientFill) {
        item->_rule = KXLInt(json[@"r"]);
    }
    return item;
}

@end

// ---------------------------------------------------------------------------------------------------------------
// Layers

@interface KXLMask : NSObject {
@public
    KXLShapeValue *_shape;
    KXLValue *_opacity;
    bool _inverted;
    NSString *_mode;
}
@end

@implementation KXLMask
@end

@interface KXLLayer : NSObject {
@public
    int _index, _parent, _type;
    double _in, _out, _start, _stretch;
    KXLTransform *_transform;
    NSArray *_items;
    NSString *_refId;
    float _width, _height;
    float _solidColor[4];
    bool _matteSource;
    NSArray *_masks;
    __unsafe_unretained KXLLayer *_parentLayer;
}
@end

@implementation KXLLayer
@end

static void KXLParseColor(NSString *hex, float *out) {
    unsigned int value = 0;
    if ([hex hasPrefix:@"#"] && hex.length >= 7) {
        [[NSScanner scannerWithString:[hex substringFromIndex:1]] scanHexInt:&value];
    }
    out[0] = ((value >> 16) & 0xff) / 255.0f;
    out[1] = ((value >> 8) & 0xff) / 255.0f;
    out[2] = (value & 0xff) / 255.0f;
    out[3] = 1;
}

static NSArray *KXLParseLayers(NSArray *json) {
    NSMutableArray *layers = [[NSMutableArray alloc] init];
    for (NSDictionary *entry in json) {
        if (![entry isKindOfClass:[NSDictionary class]]) {
            continue;
        }
        KXLLayer *layer = [[KXLLayer alloc] init];
        layer->_index = entry[@"ind"] != nil ? KXLInt(entry[@"ind"]) : -1;
        layer->_parent = entry[@"parent"] != nil ? KXLInt(entry[@"parent"]) : -1;
        layer->_type = KXLInt(entry[@"ty"]);
        layer->_in = KXLDouble(entry[@"ip"]);
        layer->_out = KXLDouble(entry[@"op"]);
        layer->_start = KXLDouble(entry[@"st"]);
        layer->_stretch = entry[@"sr"] != nil && KXLDouble(entry[@"sr"]) > 0 ? KXLDouble(entry[@"sr"]) : 1;
        layer->_transform = [KXLTransform transformWithJSON:entry[@"ks"]];
        layer->_matteSource = KXLInt(entry[@"td"]) != 0;
        if (KXLBool(entry[@"hd"])) {
            layer->_type = 3; // drawn as nothing, still a parent
        }
        if (layer->_type == 4) {
            layer->_items = KXLParseItems(entry[@"shapes"]);
        } else if (layer->_type == 0) {
            layer->_refId = entry[@"refId"];
            layer->_width = (float)KXLDouble(entry[@"w"]);
            layer->_height = (float)KXLDouble(entry[@"h"]);
        } else if (layer->_type == 1) {
            layer->_width = (float)KXLDouble(entry[@"sw"]);
            layer->_height = (float)KXLDouble(entry[@"sh"]);
            KXLParseColor(entry[@"sc"], layer->_solidColor);
        }
        NSMutableArray *masks = [[NSMutableArray alloc] init];
        for (NSDictionary *maskJSON in entry[@"masksProperties"]) {
            KXLMask *mask = [[KXLMask alloc] init];
            mask->_shape = [KXLShapeValue valueWithJSON:maskJSON[@"pt"]];
            mask->_opacity = [KXLValue valueWithJSON:maskJSON[@"o"] dim:1 fallback:100];
            mask->_inverted = KXLBool(maskJSON[@"inv"]);
            mask->_mode = maskJSON[@"mode"] ?: @"a";
            [masks addObject:mask];
        }
        layer->_masks = masks.count > 0 ? masks : nil;
        [layers addObject:layer];
    }
    for (KXLLayer *layer in layers) {
        if (layer->_parent >= 0) {
            for (KXLLayer *other in layers) {
                if (other->_index == layer->_parent && other != layer) {
                    layer->_parentLayer = other;
                    break;
                }
            }
        }
    }
    return layers;
}

// ---------------------------------------------------------------------------------------------------------------
// Rendering

@interface KXLRenderer : NSObject {
@public
    CGContextRef _context;
    double _frame;
    NSMutableData *_buffer;
    NSDictionary *_assets;
    int _depth;
}
@end

@implementation KXLRenderer

static void KXLAddGeometry(KXLRenderer *r, KXLItem *item, CGAffineTransform m, NSMutableArray *out) {
    double f = r->_frame;
    switch (item->_type) {
        case KXLItemPath: {
            CGPoint *v = NULL, *i = NULL, *o = NULL;
            bool closed = false;
            int n = [item->_shape shapeAt:f v:&v i:&i o:&o closed:&closed buffer:r->_buffer];
            KXLSubpath *path = KXLSubpathFromBezier(v, i, o, n, closed, m);
            if (path != nil) {
                [out addObject:path];
            }
            break;
        }
        case KXLItemRect: {
            float p[4], s[4];
            [item->_p valueAt:f out:p];
            [item->_s valueAt:f out:s];
            float radius = MIN([item->_r floatAt:f], MIN(s[0], s[1]) / 2);
            float x0 = p[0] - s[0] / 2, y0 = p[1] - s[1] / 2, x1 = p[0] + s[0] / 2, y1 = p[1] + s[1] / 2;
            float k = radius * 0.5523f;
            CGPoint v[8], in[8], outT[8];
            int n;
            if (radius <= 0.01f) {
                n = 4;
                v[0] = CGPointMake(x1, y0); v[1] = CGPointMake(x1, y1); v[2] = CGPointMake(x0, y1); v[3] = CGPointMake(x0, y0);
                memset(in, 0, sizeof(in));
                memset(outT, 0, sizeof(outT));
            } else {
                n = 8;
                v[0] = CGPointMake(x1 - radius, y0); in[0] = CGPointZero; outT[0] = CGPointMake(k, 0);
                v[1] = CGPointMake(x1, y0 + radius); in[1] = CGPointMake(0, -k); outT[1] = CGPointZero;
                v[2] = CGPointMake(x1, y1 - radius); in[2] = CGPointZero; outT[2] = CGPointMake(0, k);
                v[3] = CGPointMake(x1 - radius, y1); in[3] = CGPointMake(k, 0); outT[3] = CGPointZero;
                v[4] = CGPointMake(x0 + radius, y1); in[4] = CGPointZero; outT[4] = CGPointMake(-k, 0);
                v[5] = CGPointMake(x0, y1 - radius); in[5] = CGPointMake(0, k); outT[5] = CGPointZero;
                v[6] = CGPointMake(x0, y0 + radius); in[6] = CGPointZero; outT[6] = CGPointMake(0, -k);
                v[7] = CGPointMake(x0 + radius, y0); in[7] = CGPointMake(-k, 0); outT[7] = CGPointZero;
            }
            KXLSubpath *path = KXLSubpathFromBezier(v, in, outT, n, true, m);
            if (path != nil) {
                [out addObject:path];
            }
            break;
        }
        case KXLItemEllipse: {
            float p[4], s[4];
            [item->_p valueAt:f out:p];
            [item->_s valueAt:f out:s];
            float rx = s[0] / 2, ry = s[1] / 2, kx = rx * 0.5523f, ky = ry * 0.5523f;
            CGPoint v[4] = { CGPointMake(p[0], p[1] - ry), CGPointMake(p[0] + rx, p[1]), CGPointMake(p[0], p[1] + ry), CGPointMake(p[0] - rx, p[1]) };
            CGPoint in[4] = { CGPointMake(-kx, 0), CGPointMake(0, -ky), CGPointMake(kx, 0), CGPointMake(0, ky) };
            CGPoint o[4] = { CGPointMake(kx, 0), CGPointMake(0, ky), CGPointMake(-kx, 0), CGPointMake(0, -ky) };
            if (item->_reversed) {
                CGPoint rv[4] = { v[0], v[3], v[2], v[1] }, ri[4] = { o[0], o[3], o[2], o[1] }, ro[4] = { in[0], in[3], in[2], in[1] };
                KXLSubpath *path = KXLSubpathFromBezier(rv, ri, ro, 4, true, m);
                if (path != nil) {
                    [out addObject:path];
                }
            } else {
                KXLSubpath *path = KXLSubpathFromBezier(v, in, o, 4, true, m);
                if (path != nil) {
                    [out addObject:path];
                }
            }
            break;
        }
        case KXLItemStar: {
            float p[4];
            [item->_p valueAt:f out:p];
            int points = MAX(3, MIN(100, (int)roundf([item->_pt floatAt:f])));
            float outer = [item->_or floatAt:f], inner = [item->_ir floatAt:f];
            float rotation = ([item->_r floatAt:f] - 90) * (float)M_PI / 180.0f;
            bool star = item->_starType != 2;
            int n = star ? points * 2 : points;
            CGPoint *v = calloc(n, sizeof(CGPoint)), *zero = calloc(n, sizeof(CGPoint));
            for (int j = 0; j < n; j++) {
                float angle = rotation + (float)M_PI * 2 * j / n;
                float radius = star && (j % 2 == 1) ? inner : outer;
                v[j] = CGPointMake(p[0] + cosf(angle) * radius, p[1] + sinf(angle) * radius);
            }
            KXLSubpath *path = KXLSubpathFromBezier(v, zero, zero, n, true, m);
            if (path != nil) {
                [out addObject:path];
            }
            free(v);
            free(zero);
            break;
        }
        default:
            break;
    }
}

// paths of items[0..<count] (nested groups included, with their transforms), with the trims among them applied
static void KXLCollect(KXLRenderer *r, NSArray *items, NSUInteger count, CGAffineTransform m, NSMutableArray *out) {
    NSMutableArray *local = [[NSMutableArray alloc] init];
    for (NSUInteger j = 0; j < count; j++) {
        KXLItem *item = items[j];
        if (item->_type == KXLItemGroup) {
            CGAffineTransform child = item->_transform != nil ? CGAffineTransformConcat([item->_transform matrixAt:r->_frame], m) : m;
            KXLCollect(r, item->_items, item->_items.count, child, local);
        } else if (item->_type == KXLItemTrim) {
            float start = [item->_trimStart floatAt:r->_frame] / 100.0f, end = [item->_trimEnd floatAt:r->_frame] / 100.0f;
            float offset = [item->_trimOffset floatAt:r->_frame] / 360.0f;
            KXLTrim(local, start, end, offset, item->_trimIndividually);
        } else {
            KXLAddGeometry(r, item, m, local);
        }
    }
    [out addObjectsFromArray:local];
}

static float KXLScaleOf(CGAffineTransform m) {
    return sqrtf(fabsf((float)(m.a * m.d - m.b * m.c)));
}

static void KXLApplyStroke(KXLRenderer *r, KXLItem *item, CGAffineTransform m) {
    CGContextRef c = r->_context;
    float scale = KXLScaleOf(m);
    CGContextSetLineWidth(c, MAX(0.01f, [item->_width floatAt:r->_frame] * scale));
    CGContextSetLineCap(c, item->_cap == 2 ? kCGLineCapRound : (item->_cap == 3 ? kCGLineCapSquare : kCGLineCapButt));
    CGContextSetLineJoin(c, item->_join == 2 ? kCGLineJoinRound : (item->_join == 3 ? kCGLineJoinBevel : kCGLineJoinMiter));
    CGContextSetMiterLimit(c, item->_miter);
    if (item->_dashes.count > 0) {
        CGFloat lengths[16];
        size_t n = MIN((size_t)16, item->_dashes.count);
        bool any = false;
        for (size_t j = 0; j < n; j++) {
            lengths[j] = MAX(0, [item->_dashes[j] floatAt:r->_frame]) * scale;
            any = any || lengths[j] > 0;
        }
        if (n == 1) {
            lengths[1] = lengths[0];
            n = 2;
        }
        if (any) {
            CGContextSetLineDash(c, [item->_dashOffset floatAt:r->_frame] * scale, lengths, n);
        }
    } else {
        CGContextSetLineDash(c, 0, NULL, 0);
    }
}

static void KXLDrawGradient(KXLRenderer *r, KXLItem *item, CGAffineTransform m, float alpha) {
    float values[256];
    int n = [item->_colors countAt:r->_frame values:values max:256];
    int points = MAX(2, item->_colorPoints);
    if (n < points * 4) {
        return;
    }
    CGFloat components[64 * 4], locations[64];
    int count = MIN(points, 64);
    int alphaCount = (n - points * 4) / 2;
    for (int j = 0; j < count; j++) {
        locations[j] = values[j * 4];
        components[j * 4] = values[j * 4 + 1];
        components[j * 4 + 1] = values[j * 4 + 2];
        components[j * 4 + 2] = values[j * 4 + 3];
        float a = 1;
        if (alphaCount > 0) {
            // opacity stops come after the colour stops: take the one at (or interpolate to) this offset
            float *ao = values + points * 4;
            float position = values[j * 4];
            a = ao[1];
            for (int k = 0; k + 1 < alphaCount; k++) {
                float p0 = ao[k * 2], p1 = ao[k * 2 + 2];
                if (position >= p0 && position <= p1 && p1 > p0) {
                    a = ao[k * 2 + 1] + (ao[k * 2 + 3] - ao[k * 2 + 1]) * (position - p0) / (p1 - p0);
                    break;
                }
                if (position > p1) {
                    a = ao[k * 2 + 3];
                }
            }
        }
        components[j * 4 + 3] = a * alpha;
    }
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGGradientRef gradient = CGGradientCreateWithColorComponents(space, components, locations, count);
    CGColorSpaceRelease(space);
    float s[4], e[4];
    [item->_start valueAt:r->_frame out:s];
    [item->_end valueAt:r->_frame out:e];
    CGPoint start = CGPointApplyAffineTransform(CGPointMake(s[0], s[1]), m);
    CGPoint end = CGPointApplyAffineTransform(CGPointMake(e[0], e[1]), m);
    CGGradientDrawingOptions options = kCGGradientDrawsBeforeStartLocation | kCGGradientDrawsAfterEndLocation;
    if (item->_gradientType == 2) {
        CGFloat radius = hypot(end.x - start.x, end.y - start.y);
        CGContextDrawRadialGradient(r->_context, gradient, start, 0, start, radius, options);
    } else {
        CGContextDrawLinearGradient(r->_context, gradient, start, end, options);
    }
    CGGradientRelease(gradient);
}

static void KXLPaint(KXLRenderer *r, KXLItem *style, NSArray *subpaths, CGAffineTransform m, float alpha) {
    if (subpaths.count == 0) {
        return;
    }
    CGContextRef c = r->_context;
    float opacity = MAX(0, MIN(1, [style->_opacity floatAt:r->_frame] / 100.0f)) * alpha;
    if (opacity <= 0.001f) {
        return;
    }
    CGPathRef path = KXLCreatePath(subpaths);
    CGContextSaveGState(c);
    switch (style->_type) {
        case KXLItemFill: {
            float color[4];
            [style->_color valueAt:r->_frame out:color];
            CGContextSetRGBFillColor(c, color[0], color[1], color[2], opacity);
            CGContextAddPath(c, path);
            if (style->_rule == 2) {
                CGContextEOFillPath(c);
            } else {
                CGContextFillPath(c);
            }
            break;
        }
        case KXLItemStroke: {
            float color[4];
            [style->_color valueAt:r->_frame out:color];
            CGContextSetRGBStrokeColor(c, color[0], color[1], color[2], opacity);
            KXLApplyStroke(r, style, m);
            CGContextAddPath(c, path);
            CGContextStrokePath(c);
            break;
        }
        case KXLItemGradientFill:
            CGContextAddPath(c, path);
            if (style->_rule == 2) {
                CGContextEOClip(c);
            } else {
                CGContextClip(c);
            }
            KXLDrawGradient(r, style, m, opacity);
            break;
        case KXLItemGradientStroke:
            KXLApplyStroke(r, style, m);
            CGContextAddPath(c, path);
            CGContextReplacePathWithStrokedPath(c);
            CGContextClip(c);
            KXLDrawGradient(r, style, m, opacity);
            break;
        default:
            break;
    }
    CGContextRestoreGState(c);
    CGPathRelease(path);
}

// draws a group: items lower in the list are under the ones above; a fill or stroke paints the paths before it
static void KXLDrawItems(KXLRenderer *r, NSArray *items, CGAffineTransform m, float alpha) {
    for (NSInteger j = (NSInteger)items.count - 1; j >= 0; j--) {
        KXLItem *item = items[j];
        switch (item->_type) {
            case KXLItemGroup: {
                CGAffineTransform child = m;
                float childAlpha = alpha;
                if (item->_transform != nil) {
                    child = CGAffineTransformConcat([item->_transform matrixAt:r->_frame], m);
                    childAlpha *= [item->_transform opacityAt:r->_frame];
                }
                if (childAlpha > 0.001f) {
                    KXLDrawItems(r, item->_items, child, childAlpha);
                }
                break;
            }
            case KXLItemFill:
            case KXLItemStroke:
            case KXLItemGradientFill:
            case KXLItemGradientStroke: {
                NSMutableArray *subpaths = [[NSMutableArray alloc] init];
                KXLCollect(r, items, (NSUInteger)j, m, subpaths);
                KXLPaint(r, item, subpaths, m, alpha);
                break;
            }
            default:
                break;
        }
    }
}

static CGAffineTransform KXLLayerMatrix(KXLLayer *layer, double frame) {
    CGAffineTransform m = [layer->_transform matrixAt:frame];
    int guard = 0;
    for (KXLLayer *parent = layer->_parentLayer; parent != nil && guard < 32; parent = parent->_parentLayer, guard++) {
        m = CGAffineTransformConcat(m, [parent->_transform matrixAt:frame]);
    }
    return m;
}

static void KXLDrawLayers(KXLRenderer *r, NSArray *layers, double frame, CGAffineTransform base, float alpha);

static void KXLApplyMasks(KXLRenderer *r, KXLLayer *layer, CGAffineTransform m, double frame) {
    // additive masks become a clip; others (subtract, intersect) are rare in stickers and skipped
    CGMutablePathRef clip = CGPathCreateMutable();
    bool any = false;
    for (KXLMask *mask in layer->_masks) {
        if (![mask->_mode isEqualToString:@"a"] || mask->_inverted || [mask->_opacity floatAt:frame] <= 0) {
            continue;
        }
        CGPoint *v = NULL, *i = NULL, *o = NULL;
        bool closed = true;
        int n = [mask->_shape shapeAt:frame v:&v i:&i o:&o closed:&closed buffer:r->_buffer];
        KXLSubpath *subpath = KXLSubpathFromBezier(v, i, o, n, true, m);
        if (subpath != nil) {
            CGPathRef path = KXLCreatePath(@[subpath]);
            CGPathAddPath(clip, NULL, path);
            CGPathRelease(path);
            any = true;
        }
    }
    if (any) {
        CGContextAddPath(r->_context, clip);
        CGContextClip(r->_context);
    }
    CGPathRelease(clip);
}

static void KXLDrawLayer(KXLRenderer *r, KXLLayer *layer, double frame, CGAffineTransform base, float alpha) {
    if (layer->_type == 3 || layer->_matteSource) {
        return;
    }
    if (frame < layer->_in || frame >= layer->_out) {
        return;
    }
    float opacity = alpha * [layer->_transform opacityAt:frame];
    if (opacity <= 0.001f) {
        return;
    }
    CGAffineTransform m = CGAffineTransformConcat(KXLLayerMatrix(layer, frame), base);
    CGContextRef c = r->_context;
    bool saved = layer->_masks != nil || layer->_type == 0;
    if (saved) {
        CGContextSaveGState(c);
    }
    if (layer->_masks != nil) {
        KXLApplyMasks(r, layer, m, frame);
    }
    if (layer->_type == 4) {
        KXLDrawItems(r, layer->_items, m, opacity);
    } else if (layer->_type == 1) {
        CGContextSaveGState(c);
        CGContextConcatCTM(c, m);
        CGContextSetRGBFillColor(c, layer->_solidColor[0], layer->_solidColor[1], layer->_solidColor[2], opacity);
        CGContextFillRect(c, CGRectMake(0, 0, layer->_width, layer->_height));
        CGContextRestoreGState(c);
    } else if (layer->_type == 0 && r->_depth < 8) {
        NSArray *children = r->_assets[layer->_refId ?: @""];
        if (children != nil) {
            if (layer->_width > 0 && layer->_height > 0) {
                CGPathRef box = CGPathCreateWithRect(CGRectMake(0, 0, layer->_width, layer->_height), &m);
                CGContextAddPath(c, box);
                CGContextClip(c);
                CGPathRelease(box);
            }
            r->_depth++;
            KXLDrawLayers(r, children, (frame - layer->_start) / layer->_stretch, m, opacity);
            r->_depth--;
        }
    }
    if (saved) {
        CGContextRestoreGState(c);
    }
}

static void KXLDrawLayers(KXLRenderer *r, NSArray *layers, double frame, CGAffineTransform base, float alpha) {
    for (NSInteger j = (NSInteger)layers.count - 1; j >= 0; j--) {
        KXLDrawLayer(r, layers[j], frame, base, alpha);
    }
}

@end

// ---------------------------------------------------------------------------------------------------------------
// The animation

@implementation KXLottieAnimation {
    NSArray *_layers;
    NSDictionary *_assets;
}

+ (instancetype)animationWithTGSData:(NSData *)data {
    if (data.length >= 2 && ((const uint8_t *)data.bytes)[0] == 0x1f && ((const uint8_t *)data.bytes)[1] == 0x8b) {
        data = [MTGzip decompress:data maxOutputLength:4 * 1024 * 1024];
    }
    return data != nil ? [self animationWithJSONData:data] : nil;
}

+ (instancetype)animationWithJSONData:(NSData *)data {
    NSDictionary *json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if (![json isKindOfClass:[NSDictionary class]]) {
        return nil;
    }
    KXLottieAnimation *animation = [[KXLottieAnimation alloc] init];
    animation->_size = CGSizeMake(MAX(1, (float)KXLDouble(json[@"w"])), MAX(1, (float)KXLDouble(json[@"h"])));
    animation->_frameRate = KXLDouble(json[@"fr"]) > 0 ? KXLDouble(json[@"fr"]) : 30;
    animation->_inFrame = KXLDouble(json[@"ip"]);
    animation->_outFrame = MAX(animation->_inFrame + 1, KXLDouble(json[@"op"]));
    animation->_layers = KXLParseLayers(json[@"layers"]);
    NSMutableDictionary *assets = [[NSMutableDictionary alloc] init];
    for (NSDictionary *asset in json[@"assets"]) {
        if ([asset isKindOfClass:[NSDictionary class]] && asset[@"id"] != nil && [asset[@"layers"] isKindOfClass:[NSArray class]]) {
            assets[[NSString stringWithFormat:@"%@", asset[@"id"]]] = KXLParseLayers(asset[@"layers"]);
        }
    }
    animation->_assets = assets;
    return animation;
}

- (CGImageRef)copyImageAtFrame:(double)frame side:(int)side {
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(NULL, side, side, 8, side * 4, space, kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little);
    CGColorSpaceRelease(space);
    if (context == NULL) {
        return NULL;
    }
    CGContextSetAllowsAntialiasing(context, true);
    CGContextSetShouldAntialias(context, true);
    CGContextSetInterpolationQuality(context, kCGInterpolationLow);
    // Lottie's y axis points down
    CGContextTranslateCTM(context, 0, side);
    CGContextScaleCTM(context, 1, -1);
    float scale = MIN(side / _size.width, side / _size.height);
    CGAffineTransform base = CGAffineTransformMakeScale(scale, scale);
    KXLRenderer *renderer = [[KXLRenderer alloc] init];
    renderer->_context = context;
    renderer->_frame = frame;
    renderer->_buffer = [[NSMutableData alloc] init];
    renderer->_assets = _assets;
    @autoreleasepool {
        KXLDrawLayers(renderer, _layers, frame, base, 1.0f);
    }
    CGImageRef image = CGBitmapContextCreateImage(context);
    CGContextRelease(context);
    return image;
}

@end

#ifndef KX_LOTTIE_HOST
// ---------------------------------------------------------------------------------------------------------------
// The view

static dispatch_queue_t KXLottieQueue(void) {
    static dispatch_queue_t queue;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        queue = dispatch_queue_create("kx7.lottie", DISPATCH_QUEUE_SERIAL);
    });
    return queue;
}

@implementation KXLottieView {
    NSTimer *_timer;
    double _frame;
    bool _rendering;
    NSMutableArray *_cache;     // CGImages of a whole loop when it fits the budget
    int _side;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self != nil) {
        self.userInteractionEnabled = false;
        self.backgroundColor = [UIColor clearColor];
        _maxFrameRate = 10;
        _loops = true;
    }
    return self;
}

- (void)dealloc {
    [_timer invalidate];
}

- (void)setAnimation:(KXLottieAnimation *)animation {
    if (_animation == animation) {
        return;
    }
    [self stop];
    _animation = animation;
    _cache = nil;
    _frame = animation.inFrame;
    self.layer.contents = nil;
    if (animation != nil) {
        [self renderFrame:_frame];
    }
}

- (void)willMoveToWindow:(UIWindow *)newWindow {
    [super willMoveToWindow:newWindow];
    if (newWindow == nil) {
        [self stop];
    }
}

- (int)pixelSide {
    // a Cortex-A8 draws a sticker frame in tens of milliseconds: keep frames small (and the loop cacheable)
    CGFloat scale = [UIScreen mainScreen].scale;
    int cap = scale > 1.5f ? 180 : 128;
    return MAX(16, MIN(cap, (int)(MAX(self.bounds.size.width, self.bounds.size.height) * scale)));
}

- (void)play {
    if (_animation == nil || _timer != nil) {
        return;
    }
    double fps = MIN(_maxFrameRate, _animation.frameRate);
    _timer = [NSTimer timerWithTimeInterval:1.0 / fps target:self selector:@selector(tick) userInfo:nil repeats:true];
    [[NSRunLoop mainRunLoop] addTimer:_timer forMode:NSRunLoopCommonModes];
}

- (void)stop {
    [_timer invalidate];
    _timer = nil;
}

- (void)tick {
    if (_rendering) {
        return; // the device is behind: skip a frame rather than queue up
    }
    double step = _animation.frameRate / MIN(_maxFrameRate, _animation.frameRate);
    _frame += step;
    if (_frame >= _animation.outFrame) {
        if (!_loops) {
            [self stop];
            return;
        }
        _frame = _animation.inFrame;
    }
    [self renderFrame:_frame];
}

- (void)renderFrame:(double)frame {
    KXLottieAnimation *animation = _animation;
    int side = [self pixelSide];
    if (side != _side) {
        _side = side;
        _cache = nil;
    }
    double step = animation.frameRate / MIN(_maxFrameRate, animation.frameRate);
    NSUInteger index = (NSUInteger)MAX(0, floor((frame - animation.inFrame) / step));
    if (index < _cache.count && _cache[index] != [NSNull null]) {
        self.layer.contents = _cache[index];
        return;
    }
    _rendering = true;
    __weak KXLottieView *weakSelf = self;
    dispatch_async(KXLottieQueue(), ^{
        CGImageRef image = [animation copyImageAtFrame:frame side:side];
        dispatch_async(dispatch_get_main_queue(), ^{
            KXLottieView *view = weakSelf;
            if (view != nil && view->_animation == animation) {
                view->_rendering = false;
                if (image != NULL) {
                    view.layer.contents = (__bridge id)image;
                    [view rememberImage:image index:index side:side];
                }
            }
            if (image != NULL) {
                CGImageRelease(image);
            }
        });
    });
}

- (void)rememberImage:(CGImageRef)image index:(NSUInteger)index side:(int)side {
    // keep a whole loop only while it stays under ~4 MB: the 3GS has 256 MB for everything
    double step = _animation.frameRate / MIN(_maxFrameRate, _animation.frameRate);
    NSUInteger frames = (NSUInteger)ceil((_animation.outFrame - _animation.inFrame) / step);
    if ((double)frames * side * side * 4 > 4.0 * 1024 * 1024 || side != _side) {
        return;
    }
    if (_cache == nil) {
        _cache = [[NSMutableArray alloc] init];
    }
    while (_cache.count <= index) {
        [_cache addObject:[NSNull null]];
    }
    _cache[index] = (__bridge id)image;
}

@end

#endif

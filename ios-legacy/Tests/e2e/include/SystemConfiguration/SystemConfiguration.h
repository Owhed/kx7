#include "e2e_compat.h"
#include <dispatch/dispatch.h>
typedef const void *SCNetworkReachabilityRef;
typedef uint32_t SCNetworkReachabilityFlags;
enum { kSCNetworkReachabilityFlagsReachable = 2, kSCNetworkReachabilityFlagsIsWWAN = 1 << 18, kSCNetworkReachabilityFlagsConnectionRequired = 4, kSCNetworkReachabilityFlagsConnectionOnTraffic = 8, kSCNetworkReachabilityFlagsInterventionRequired = 16, kSCNetworkReachabilityFlagsConnectionOnDemand = 32, kSCNetworkReachabilityFlagsIsLocalAddress = 1 << 16, kSCNetworkReachabilityFlagsIsDirect = 1 << 17, kSCNetworkReachabilityFlagsTransientConnection = 1 };
typedef struct { CFIndex version; void *info; const void *(*retain)(const void *); void (*release)(const void *); CFStringRef (*copyDescription)(const void *); } SCNetworkReachabilityContext;
typedef void (*SCNetworkReachabilityCallBack)(SCNetworkReachabilityRef, SCNetworkReachabilityFlags, void *);
static inline SCNetworkReachabilityRef SCNetworkReachabilityCreateWithAddress(void *a, const struct sockaddr *s) { (void)a; (void)s; return (void *)1; }
static inline bool SCNetworkReachabilitySetCallback(SCNetworkReachabilityRef r, SCNetworkReachabilityCallBack c, SCNetworkReachabilityContext *x) { (void)r; (void)c; (void)x; return true; }
static inline bool SCNetworkReachabilitySetDispatchQueue(SCNetworkReachabilityRef r, dispatch_queue_t q) { (void)r; (void)q; return true; }
static inline bool SCNetworkReachabilityGetFlags(SCNetworkReachabilityRef r, SCNetworkReachabilityFlags *f) { (void)r; *f = 2; return true; }

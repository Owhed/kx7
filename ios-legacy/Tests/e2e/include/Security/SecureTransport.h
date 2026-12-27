#include "e2e_compat.h"
typedef void *SSLContextRef;
typedef int SSLProtocol;
typedef int SSLCipherSuite;
typedef int SSLSessionOption;
typedef int SSLSessionState;
enum { errSSLWouldBlock = -9803, errSSLClosedGraceful = -9805, errSSLClosedAbort = -9806, errSSLClosedNoNotify = -9816, errSSLPeerAuthCompleted = -9841, errSSLClientCertRequested = -9842, kSSLClientSide = 1, kSSLServerSide = 0, kSSLStreamType = 0, kSSLHandshake = 1, kSSLConnected = 2, kSSLSessionOptionBreakOnServerAuth = 0, kSSLSessionOptionBreakOnClientAuth = 2, kSSLSessionOptionFalseStart = 3, kNeverAuthenticate = 0, kAlwaysAuthenticate = 1, kTryAuthenticate = 2, kSSLProtocol3 = 2, kTLSProtocol1 = 4, kSSLProtocolUnknown = 0, kSSLProtocolAll = 6, kTLSProtocol12 = 8 };
typedef int SSLAuthenticate;

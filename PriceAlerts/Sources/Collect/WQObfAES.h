//
//  WQObfAES.h
//
//  私有 API / 路径的 AES-256-CBC + HMAC-SHA256 混淆。
//  只换字符串，不改逻辑。
//

#ifndef WQObfAES_h
#define WQObfAES_h

#include <stddef.h>
#include <stdint.h>

#include "WQObfAESData.h"

#ifdef __cplusplus
extern "C" {
#endif

/// 解密 kAxx 到 out。返回 out 或 NULL（MAC 不符 / 缓冲不够 / padding 错）。
char *WQObfAesDecrypt(uint32_t seq, const uint8_t *blob, size_t len, char *out, size_t cap);

/// containermanagerd 的 dylib 路径
const char *WQObfAesContainermanagerPath(void);
/// sandbox dylib 路径
const char *WQObfAesSandboxPath(void);

/// 同一表达式内用（dlsym / getxattr / dlopen 的参数位）。
/// 缓冲在语句结束时失效，不能赋给变量后跨语句用。
/// 用法：WQS(kA08, 8) —— 直接传数组名和序号，避免 08/09 被当成八进制。
#define WQS(arr, seq) ({                                           \
    char _wqs_[192] = {0};                                         \
    WQObfAesDecrypt((seq), (arr), sizeof(arr), _wqs_, sizeof(_wqs_)); \
    _wqs_;                                                         \
})

/// NSString 版本，同一表达式内用
#define WQNS(arr, seq) ({                                          \
    char _wqn_[192] = {0};                                         \
    NSString *_s_ = nil;                                           \
    if (WQObfAesDecrypt((seq), (arr), sizeof(arr), _wqn_, sizeof(_wqn_)) && _wqn_[0]) \
        _s_ = [NSString stringWithUTF8String:_wqn_];               \
    _s_ ?: @"";                                                    \
})

#ifdef __cplusplus
}
#endif

#endif /* WQObfAES_h */

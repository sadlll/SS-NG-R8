//
//  ProxyConfHelper.m
//  ShadowsocksX-NG
//
//  Created by 邱宇舟 on 16/6/10.
//  Copyright © 2016年 qiuyuzhou. All rights reserved.
//

#import "ProxyConfHelper.h"
#import "Configure.h"
#import "ShadowsocksX_NG-Swift.h"
#import <netdb.h>
#import "proxy_conf_helper_version.h"

#define kShadowsocksHelper @"/Library/Application Support/ShadowsocksX-NG-R8/proxy_conf_helper"

@implementation ProxyConfHelper

GCDWebServer *webServer = nil;

+ (BOOL)isVersionOk {
    NSTask *task;
    task = [[NSTask alloc] init];
    [task setLaunchPath:kShadowsocksHelper];
    
    NSArray *args;
    args = [NSArray arrayWithObjects:@"-v", nil];
    [task setArguments: args];
    
    NSPipe *pipe;
    pipe = [NSPipe pipe];
    [task setStandardOutput:pipe];
    
    NSFileHandle *fd;
    fd = [pipe fileHandleForReading];
    
    [task launch];
    
    NSData *data;
    data = [fd readDataToEndOfFile];
    
    NSString *str;
    str = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    
    if (![str isEqualToString:kProxyConfHelperVersion]) {
        return NO;
    }
    return YES;
}

+ (void)install {
    NSFileManager *fileManager = [NSFileManager defaultManager];
    if (![fileManager fileExistsAtPath:kShadowsocksHelper] || ![self isVersionOk]) {
        NSString *helperPath = [NSString stringWithFormat:@"%@/%@", [[NSBundle mainBundle] resourcePath], @"install_helper.sh"];
        NSLog(@"run install script: %@", helperPath);
        NSDictionary *error;
        NSString *script = [NSString stringWithFormat:@"do shell script \"bash %@\" with administrator privileges", helperPath];
        NSAppleScript *appleScript = [[NSAppleScript new] initWithSource:script];
        if ([appleScript executeAndReturnError:&error]) {
            NSLog(@"installation success");
        } else {
            NSLog(@"installation failure");
        }
    }
}

+ (void)callHelper:(NSArray*) arguments {
    NSTask *task;
    task = [[NSTask alloc] init];
    [task setLaunchPath:kShadowsocksHelper];

    // this log is very important
    NSLog(@"run shadowsocks helper: %@", kShadowsocksHelper);
    [task setArguments:arguments];

    NSPipe *stdoutpipe;
    stdoutpipe = [NSPipe pipe];
    [task setStandardOutput:stdoutpipe];

    NSPipe *stderrpipe;
    stderrpipe = [NSPipe pipe];
    [task setStandardError:stderrpipe];

    NSFileHandle *file;
    file = [stdoutpipe fileHandleForReading];

    [task launch];

    NSData *data;
    data = [file readDataToEndOfFile];

    NSString *string;
    string = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    if (string.length > 0) {
        NSLog(@"%@", string);
    }

    file = [stderrpipe fileHandleForReading];
    data = [file readDataToEndOfFile];
    string = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    if (string.length > 0) {
        NSLog(@"%@", string);
    }
}

+ (void)addArguments4ManualSpecifyNetworkServices:(NSMutableArray*) args {
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    
    if (![defaults boolForKey:USERDEFAULTS_AUTO_CONFIGURE_NETWORK_SERVICES]) {
        NSArray* serviceKeys = [defaults arrayForKey:USERDEFAULTS_PROXY4_NETWORK_SERVICES];
        if (serviceKeys) {
            for (NSString* key in serviceKeys) {
                [args addObject:@"--network-service"];
                [args addObject:key];
            }
        }
    }
    
    NSString* rawExceptions = [defaults stringForKey:USERDEFAULTS_PROXY_EXCEPTIONS];
    if (rawExceptions) {
        NSCharacterSet* whites = [NSCharacterSet whitespaceAndNewlineCharacterSet];
        NSMutableCharacterSet* seps = [NSMutableCharacterSet characterSetWithCharactersInString:@",、"];
        [seps formUnionWithCharacterSet:whites];

        NSArray* exceptions = [rawExceptions componentsSeparatedByCharactersInSet:seps];
        for (NSString* domainOrHost in exceptions) {
            if ([domainOrHost length] > 0) {
                [args addObject:@"-x"];
                [args addObject:domainOrHost];
            }
        }
    }
}

+ (void)enablePACProxy:(NSString*) PACFilePath {
    NSString *url = [self startPACServer:PACFilePath];
    if (!url) return;
    NSMutableArray* args = [@[@"--mode", @"auto", @"--pac-url", url]mutableCopy];
    
    [self addArguments4ManualSpecifyNetworkServices:args];
    [self callHelper:args];
}

+ (void)enableGlobalProxy {
    NSUInteger port = [[NSUserDefaults standardUserDefaults]integerForKey:USERDEFAULTS_LOCAL_SOCKS5_LISTEN_PORT];
    
    NSMutableArray* args = [@[@"--mode", @"global", @"--port"
                              , [NSString stringWithFormat:@"%lu", (unsigned long)port]]mutableCopy];
    
    if ([[NSUserDefaults standardUserDefaults] boolForKey:USERDEFAULTS_LOCAL_HTTP_ON] && [[NSUserDefaults standardUserDefaults] boolForKey:USERDEFAULTS_LOCAL_HTTP_FOLLOW_GLOBAL]) {
        NSUInteger privoxyPort = [[NSUserDefaults standardUserDefaults]integerForKey:USERDEFAULTS_LOCAL_HTTP_LISTEN_PORT];

        [args addObject:@"--privoxy-port"];
        [args addObject:[NSString stringWithFormat:@"%lu", (unsigned long)privoxyPort]];
    }
    
    [self addArguments4ManualSpecifyNetworkServices:args];
    [self callHelper:args];
}

+ (void)enableWhiteListProxy {
    // 基于全局socks5代理下使用ACL文件来进行白名单代理 不需要使用pac文件
    NSUInteger port = [[NSUserDefaults standardUserDefaults]integerForKey:USERDEFAULTS_LOCAL_SOCKS5_LISTEN_PORT];
    
    NSMutableArray* args = [@[@"--mode", @"global", @"--port"
                              , [NSString stringWithFormat:@"%lu", (unsigned long)port]]mutableCopy];
    
    if ([[NSUserDefaults standardUserDefaults] boolForKey:USERDEFAULTS_LOCAL_HTTP_ON] && [[NSUserDefaults standardUserDefaults] boolForKey:USERDEFAULTS_LOCAL_HTTP_FOLLOW_GLOBAL]) {
        NSUInteger privoxyPort = [[NSUserDefaults standardUserDefaults]integerForKey:USERDEFAULTS_LOCAL_HTTP_LISTEN_PORT];
        
        [args addObject:@"--privoxy-port"];
        [args addObject:[NSString stringWithFormat:@"%lu", (unsigned long)privoxyPort]];
    }
    
    [self addArguments4ManualSpecifyNetworkServices:args];
    [self callHelper:args];
}

+ (void)disableProxy:(NSString*) PACFilePath {
    NSMutableArray* args = [@[@"--mode", @"off"]mutableCopy];
    [self addArguments4ManualSpecifyNetworkServices:args];
    [self callHelper:args];
}

+ (NSString*)startPACServer:(NSString*) PACFilePath {
    NSString *directory = [NSHomeDirectory() stringByAppendingPathComponent:@".ShadowsocksX-NG"];
    NSString *rules = [directory stringByAppendingPathComponent:@"gfwlist.js"];
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    NSString * address = [defaults stringForKey:USERDEFAULTS_PAC_SERVER_LISTEN_ADDRESS];
    NSInteger port = [defaults integerForKey:USERDEFAULTS_PAC_SERVER_LISTEN_PORT];
    if (port < 1 || port > UINT16_MAX) port = 8090;

    if (address.length == 0) {
        address = @"127.0.0.1";
    }
    // Bind to localhost only when the configured address is a loopback address;
    // otherwise bind to all interfaces (0.0.0.0) so the PAC file is reachable
    // from other hosts on the LAN via the configured address.
    BOOL bindToLocalhost = [address isEqualToString:@"127.0.0.1"] || [address isEqualToString:@"localhost"];

    static BOOL localOnly;
    static NSString *currentPath;
    NSString *routerPath = [PACFilePath isEqualToString:@"hi"] ? @"/proxy.pac" : [@"/" stringByAppendingString:PACFilePath];
    if (!webServer.isRunning || webServer.port != port || bindToLocalhost != localOnly ||
        ![currentPath isEqualToString:routerPath]) {
        [self stopPACServer];
        webServer = [[GCDWebServer alloc] init];
        [self addPACRoute:@"/proxy.pac" file:rules lan:NO];
        [self addPACRoute:@"/lan.pac" file:rules lan:YES];
        if (![PACFilePath isEqualToString:@"hi"]) {
            [self addPACRoute:routerPath file:[directory stringByAppendingPathComponent:PACFilePath] lan:NO];
        }
        localOnly = bindToLocalhost;
        currentPath = routerPath;
        NSError *error = nil;
        if (![webServer startWithOptions:@{GCDWebServerOption_BindToLocalhost:@(bindToLocalhost),
                                           GCDWebServerOption_Port:@(port)} error:&error]) {
            NSLog(@"Failed to start PAC server: %@", error);
            return nil;
        }
    }
    return [NSString stringWithFormat:@"http://127.0.0.1:%ld%@", (long)port, routerPath];
}

+ (void)addPACRoute:(NSString *)path file:(NSString *)file lan:(BOOL)lan {
    [webServer addHandlerForMethod:@"GET" path:path requestClass:GCDWebServerRequest.class
                     processBlock:^GCDWebServerResponse *(GCDWebServerRequest *request) {
        NSData *data = [NSData dataWithContentsOfFile:file];
        if (!data) return [GCDWebServerResponse responseWithStatusCode:404];
        if (lan) {
            char host[NI_MAXHOST];
            NSData *address = request.localAddressData;
            if (getnameinfo(address.bytes, (socklen_t)address.length, host, sizeof(host),
                            NULL, 0, NI_NUMERICHOST) != 0) {
                return [GCDWebServerResponse responseWithStatusCode:500];
            }
            data = [PACServer render:data host:@(host) query:request.query];
            if (!data) return [GCDWebServerResponse responseWithStatusCode:500];
        }
        GCDWebServerResponse *response = [GCDWebServerDataResponse responseWithData:data
            contentType:@"application/x-ns-proxy-autoconfig"];
        [response setValue:@"no-cache" forAdditionalHeader:@"Cache-Control"];
        return response;
    }];
}

+ (void)stopPACServer {
    if ([webServer isRunning]) {
        [webServer stop];
    }
}

@end

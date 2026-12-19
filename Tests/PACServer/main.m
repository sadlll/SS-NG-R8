#import "ProxyConfHelper.h"
#import "Configure.h"

int main(int argc, const char **argv) {
    @autoreleasepool {
        if (![NSHomeDirectory() isEqualToString:@(argv[1])]) return 1;
        NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
        [defaults setVolatileDomain:@{
            USERDEFAULTS_PAC_SERVER_LISTEN_ADDRESS: @"0.0.0.0",
            USERDEFAULTS_PAC_SERVER_LISTEN_PORT: @48090,
            @"LANPAC.ProbeDomain": @"mac.ts.net",
            @"LANPAC.Protocol": @"socks5", USERDEFAULTS_LOCAL_SOCKS5_LISTEN_PORT: @50000
        } forName:NSArgumentDomain];
        GCDWebServer *busy = [GCDWebServer new];
        if (![busy startWithOptions:@{GCDWebServerOption_Port:@48090,
                                      GCDWebServerOption_BindToLocalhost:@YES} error:NULL]) return 4;
        if ([ProxyConfHelper startPACServer] != nil) return 5;
        [busy stop];
        NSString *url = [ProxyConfHelper startPACServer];
        if (![url isEqualToString:@"http://127.0.0.1:48090/proxy.pac"]) return 2;
        if (![[ProxyConfHelper startPACServer] isEqualToString:url]) return 3;
        printf("ready\n");
        fflush(stdout);
        [NSRunLoop.mainRunLoop run];
    }
}

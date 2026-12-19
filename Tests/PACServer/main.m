#import "ProxyConfHelper.h"
#import "Configure.h"
extern GCDWebServer *webServer;

int main(int argc, const char **argv) {
    @autoreleasepool {
        if (![NSHomeDirectory() isEqualToString:@(argv[1])]) return 1;
        NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
        [defaults setVolatileDomain:@{
            USERDEFAULTS_PAC_SERVER_LISTEN_ADDRESS: @"127.0.0.1",
            USERDEFAULTS_PAC_SERVER_LISTEN_PORT: @48090,
            @"LANPAC.Protocol": @"socks5", USERDEFAULTS_LOCAL_SOCKS5_LISTEN_PORT: @50000
        } forName:NSArgumentDomain];
        NSString *url = [ProxyConfHelper startPACServer:@"hi"];
        if (![url isEqualToString:@"http://127.0.0.1:48090/proxy.pac"]) return 2;
        GCDWebServer *original = webServer;
        [ProxyConfHelper startPACServer:@"hi"];
        if (webServer != original || !webServer.isRunning) return 3;
        printf("ready\n");
        fflush(stdout);
        [NSRunLoop.mainRunLoop run];
    }
}

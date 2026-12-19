//
//  AppDelegate.swift
//  ShadowsocksX-NG
//
//  Created by 邱宇舟 on 16/6/5.
//  Copyright © 2016年 qiuyuzhou. All rights reserved.
//

import Cocoa
import ServiceManagement

let KILL_LAUNCHER = Notification.Name("ShadowsocksX_NG_R8_KILL_LAUNCHER")
let LAUNCHER_APPID = "com.qiuyuzhou.ShadowsocksX-NG.LaunchAtLoginHelper"

@NSApplicationMain
class AppDelegate: NSObject, NSApplicationDelegate {
    // MARK: Application function
    
    func applicationDidFinishLaunching(_ aNotification: Notification) {
        LANPACDiscovery.refresh()
        // Handle ss url scheme
        
        let runningApps = NSWorkspace.shared.runningApplications
        let isRunning = !runningApps.filter { $0.bundleIdentifier == LAUNCHER_APPID }.isEmpty
        if isRunning {
            DistributedNotificationCenter.default().post(name: KILL_LAUNCHER, object: Bundle.main.bundleIdentifier!)
        }
    }
    
    func applicationWillTerminate(_ notification: Notification) {
        ConnectTestigManager.shared.cancel()
    }

    static func stopSSR(finish: @escaping()->()) {
        StopSSLocal { (s) in
            StopPrivoxy { (ss) in
                ProxyConfHelper.stopPACServer()
                ProxyConfHelper.disableProxy("hi")
                let defaults = UserDefaults.standard
                defaults.set(false, forKey: USERDEFAULTS_SHADOWSOCKS_ON)
                defaults.synchronize()
                DispatchQueue.main.async {
                    finish()
                }
            }
        }
    }
    
    static func getLauncherStatus() -> Bool {
        let jobs = SMCopyAllJobDictionaries(kSMDomainUserLaunchd).takeRetainedValue() as? [[String: AnyObject]]
        let autoLaunchRegistered = jobs?.contains(where: { $0["Label"] as! String == LAUNCHER_APPID }) ?? false
        return autoLaunchRegistered
    }
    
    static func setLauncherStatus(open: Bool) {
        SMLoginItemSetEnabled(LAUNCHER_APPID as CFString, open)
    }
}

enum LANPACDiscovery {
    private static let worker = DispatchQueue(label: "LANPACDiscovery", qos: .utility)

    static func refresh(_ completion: ((TailscaleSelf, [LANPACEntrance]) -> Void)? = nil) {
        worker.async {
            let status = OverlayInspector.tailscaleSelf()
            PACServer.updateMagicDNS(status.magicDNS)
            let entrances = LANPACEntrance.list(interfaces: LANInterface.snapshot(),
                                                 ipv4: status.ipv4, magicDNS: status.magicDNS)
            DispatchQueue.main.async { completion?(status, entrances) }
        }
    }
}

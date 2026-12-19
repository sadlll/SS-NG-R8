//
//  PACUtils.swift
//  ShadowsocksX-NG
//
//  Created by 邱宇舟 on 16/6/9.
//  Copyright © 2016年 qiuyuzhou. All rights reserved.
//

import Foundation
import Alamofire

let OldErrorPACRulesDirPath = NSHomeDirectory() + "/.ShadowsocksX-NE/"

let PACRulesDirPath = NSHomeDirectory() + "/.ShadowsocksX-NG/"
let PACUserRuleFilePath = PACRulesDirPath + "user-rule.txt"
let GFWListFilePath = PACRulesDirPath + "gfwlist.txt"

let ACLWhiteListFilePath = PACRulesDirPath + "chn.acl"
let ACLBackCHNFilePath = PACRulesDirPath + "backchn.acl"
let ACLGFWListFilePath = PACRulesDirPath + "gfwlist.acl"

func SyncPac() {
    if !GeneratePACFile() { NSLog("GeneratePACFile failed!") }
}

func GeneratePACFile() -> Bool {
    let fileMgr = FileManager.default
    do {
        if !fileMgr.fileExists(atPath: PACRulesDirPath) {
            if fileMgr.fileExists(atPath: OldErrorPACRulesDirPath) {
                try fileMgr.moveItem(atPath: OldErrorPACRulesDirPath, toPath: PACRulesDirPath)
            } else {
                try fileMgr.createDirectory(atPath: PACRulesDirPath, withIntermediateDirectories: true)
            }
        }
        let resources = [GFWListFilePath, PACUserRuleFilePath, ACLWhiteListFilePath, ACLBackCHNFilePath, ACLGFWListFilePath]
        for path in resources where !fileMgr.fileExists(atPath: path) {
            let name = URL(fileURLWithPath: path).lastPathComponent
            guard let source = Bundle.main.path(forResource: name, ofType: nil) else { return false }
            try fileMgr.copyItem(atPath: source, toPath: path)
        }
    } catch {
        NSLog("Cannot initialize PAC rules: %@", error.localizedDescription)
        return false
    }
    guard PACServer.localPAC() != nil else { return false }
    if let rules = try? String(contentsOfFile: PACUserRuleFilePath, encoding: .utf8) {
        ACLFromUserRule(userRuleLines: rules.components(separatedBy: .newlines))
    }
    return true
}

func UpdatePACFromGFWList(finish:@escaping()->()) {
    // Make the dir if rulesDirPath is not exesited.
    if !FileManager.default.fileExists(atPath: PACRulesDirPath) {
        do {
            try FileManager.default.createDirectory(atPath: PACRulesDirPath, withIntermediateDirectories: true, attributes: nil)
        } catch {
            
        }
    }
    
    let url = UserDefaults.standard.string(forKey: USERDEFAULTS_GFW_LIST_URL)
    Network.session(useProxy: true).request(url!).responseString { response in
        do {
            let value = try response.result.get()
            try value.write(toFile: GFWListFilePath, atomically: true, encoding: String.Encoding.utf8)
            if GeneratePACFile() {
                // Popup a user notification
                postUserNotification(title: "PAC has been updated by latest GFW List.".localized)
            }
            finish()
        } catch {
            // Popup a user notification
            postUserNotification(title: "Failed to download latest GFW List.".localized)
            finish()
        }
    }
}

func ACLFromUserRule(userRuleLines:[String]){
    do {
        var AutoACL = try String(contentsOfFile: ACLGFWListFilePath, encoding: String.Encoding.utf8)
        var WhiteACL = try String(contentsOfFile: ACLWhiteListFilePath, encoding: String.Encoding.utf8)
        let rule = userRuleLines.filter({ (s: String) -> Bool in
            if s.isEmpty {
                return false
            }
            let c = s[s.startIndex]
            if c == "!" || c == "[" {
                return false
            }
            return true
        })
        rule.forEach({ (s: String) -> Void in
            // add the @@ to whitelist and other to GFWList
            if (s.hasPrefix("@@")){
                let str = s.replacingOccurrences(of: "@@", with: "").components(separatedBy: ".").joined(separator:"\\.").replacingOccurrences(of: "*\\.", with: "^(.*\\.)?")
                if (!WhiteACL.contains(str)){
                    WhiteACL += (str + "$\n")

                }
            }
            if (s.hasPrefix("||")){
                let str = s.replacingOccurrences(of: "||", with: "").components(separatedBy: ".").joined(separator:"\\.").replacingOccurrences(of: "*\\.", with: "^(.*\\.)?")
                if (!AutoACL.contains(str)){
                    AutoACL += (str + "$\n")
                }
            }
        })
        // write file back to ACL
        try WhiteACL.data(using: String.Encoding.utf8)?
            .write(to: URL(fileURLWithPath: ACLWhiteListFilePath), options: .atomic)
        try AutoACL.data(using: String.Encoding.utf8)?
            .write(to: URL(fileURLWithPath: ACLGFWListFilePath), options: .atomic)
    } catch {
        
    }
}

func UpdateACL(finish:@escaping()->()) {
    if !FileManager.default.fileExists(atPath: PACRulesDirPath) {
        do {
            try FileManager.default.createDirectory(atPath: PACRulesDirPath, withIntermediateDirectories: true, attributes: nil)
        } catch {
            
        }
    }
    let timeout = DispatchTime.now()+2
    let queue = DispatchQueue(label: "UpdateALCLists")
    let group = DispatchGroup()
    queue.async(group: group, qos: .default) {
        if let url = UserDefaults.standard.string(forKey: USERDEFAULTS_ACL_WHITE_LIST_URL) {
            group.enter()
            Network.session(useProxy: true).request(url).responseString { response in
                do {
                    let value = try response.result.get()
                    try value.write(toFile: ACLWhiteListFilePath, atomically: true, encoding: String.Encoding.utf8)
                    if GeneratePACFile() {
                        // Popup a user notification
                        postUserNotification(title: "White List update succeed.".localized)
                    }
                    group.leave()
                } catch {
                    // Popup a user notification
                    postUserNotification(title: "Failed to download latest White List update succeed.".localized)
                    group.leave()
                }
            }
            let _ = group.wait(timeout: timeout)
        }
    }
    queue.async(group: group, qos: .default) {
        if let IPURL = UserDefaults.standard.string(forKey: USERDEFAULTS_ACL_AUTO_LIST_URL) {
            group.enter()
            Network.session(useProxy: true).request(IPURL).responseString { response in
                do {
                    let value = try response.result.get()
                    try value.write(toFile: ACLGFWListFilePath, atomically: true, encoding: String.Encoding.utf8)
                    if GeneratePACFile() {
                        // Popup a user notification
                        postUserNotification(title: "Black List update succeed.".localized)
                    }
                    group.leave()
                } catch {
                    // Popup a user notification
                    postUserNotification(title: "Failed to download latest Black List update succeed.".localized)
                    group.leave()
                }
            }
            let _ = group.wait(timeout: timeout)
        }
    }
    queue.async(group: group, qos: .default) {
        if let backURL = UserDefaults.standard.string(forKey: USERDEFAULTS_ACL_PROXY_BACK_CHN_URL) {
            group.enter()
            Network.session(useProxy: true).request(backURL).responseString { response in
                do {
                    let value = try response.result.get()
                    try value.write(toFile: ACLBackCHNFilePath, atomically: true, encoding: String.Encoding.utf8)
                    if GeneratePACFile() {
                        // Popup a user notification
                        postUserNotification(title: "BackCHN List update succeed.".localized)
                    }
                    group.leave()
                }catch {
                    // Popup a user notification
                    postUserNotification(title: "Failed to download latest BackCHN List update succeed.".localized)
                    group.leave()
                }
            }
            let _ = group.wait(timeout: timeout)
        }
    }
    group.notify(queue: DispatchQueue.main) {
        finish()
    }
}

//
//  ModeSwitch.swift
//  ShadowsocksX-NG
//
//  Created by ParadiseDuo on 2020/5/12.
//  Copyright © 2020 qiuyuzhou. All rights reserved.
//

import Foundation


enum Mode {
    case PAC
    case GLOBAL
    case ACLAUTO
    case WHITELIST
    case MANUAL
    case CHINA
    
    enum Change {
        case unchanged, systemOnly, reloadSSLocal
    }

    func select(in defaults: UserDefaults) -> Change {
        let mode: String
        let acl: String
        switch self {
        case .PAC: (mode, acl) = ("auto", "")
        case .GLOBAL: (mode, acl) = ("global", "")
        case .MANUAL: (mode, acl) = ("manual", "")
        case .ACLAUTO: (mode, acl) = ("whiteList", "gfwlist.acl")
        case .WHITELIST: (mode, acl) = ("whiteList", "chn.acl")
        case .CHINA: (mode, acl) = ("whiteList", "backchn.acl")
        }
        let previous = defaults.string(forKey: USERDEFAULTS_SHADOWSOCKS_RUNNING_MODE)
        let previousACL = previous == "whiteList" ? defaults.string(forKey: USERDEFAULTS_ACL_FILE_NAME) ?? "" : ""
        guard previous != mode || previousACL != acl else { return .unchanged }
        defaults.set(mode, forKey: USERDEFAULTS_SHADOWSOCKS_RUNNING_MODE)
        defaults.set(acl, forKey: USERDEFAULTS_ACL_FILE_NAME)
        return previousACL == acl ? .systemOnly : .reloadSSLocal
    }
}

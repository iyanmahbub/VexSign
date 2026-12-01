//  VexSignWidgetExtensionBundle.swift
//  VexSign

import SwiftUI
import WidgetKit

@main
struct VexSignWidgetExtensionBundle: WidgetBundle {
    var body: some Widget {
        DownloadLiveActivity()
        SigningLiveActivity()
        VexSignStatusWidget()
        VexSignRepoAppsWidget()
        if #available(iOS 18.0, *) {
            VexSignRefreshControlWidget()
            VexSignSignerControlWidget()
        }
    }
}

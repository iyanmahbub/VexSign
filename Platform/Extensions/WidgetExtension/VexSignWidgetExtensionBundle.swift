//  VexSignWidgetExtensionBundle.swift
//  VexSign

import WidgetKit
import SwiftUI

@main
struct VexSignWidgetExtensionBundle: WidgetBundle {
    var body: some Widget {
        DownloadLiveActivity()
        SigningLiveActivity()
        VexSignStatusWidget()
        VexSignRepoAppsWidget()
    }
}

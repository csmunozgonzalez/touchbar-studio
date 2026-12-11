// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (c) 2026 Cristian Stiven Muñoz González

import Foundation
import AppKit
@preconcurrency import UserNotifications

// MARK: - Native macOS Notification Helper (Displays TouchBar Studio App Icon)

@MainActor
final class NotificationHelper: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationHelper()
    private var isConfigured = false

    private override init() {
        super.init()
    }

    func configure() {
        guard !isConfigured, Bundle.main.bundleIdentifier != nil else { return }
        isConfigured = true
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.getNotificationSettings { settings in
            if settings.authorizationStatus == .notDetermined {
                center.requestAuthorization(options: [.alert, .sound]) { _, _ in }
            }
        }
    }

    func post(title: String, body: String, identifier: String? = nil, playDefaultSound: Bool = false) {
        guard Bundle.main.bundleIdentifier != nil else { return }
        if !isConfigured { configure() }

        let center = UNUserNotificationCenter.current()
        let reqID = identifier ?? "com.cristian.touchbar-studio.\(UUID().uuidString)"

        let sendNow = {
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            if playDefaultSound {
                content.sound = .default
            }
            let request = UNNotificationRequest(identifier: reqID, content: content, trigger: nil)
            center.add(request, withCompletionHandler: nil)
        }

        center.getNotificationSettings { settings in
            switch settings.authorizationStatus {
            case .authorized, .provisional:
                sendNow()
            case .notDetermined:
                center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
                    if granted { sendNow() }
                }
            default:
                break
            }
        }
    }

    // Show banners even when TouchBar Studio window is active in foreground
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list, .sound])
    }
}

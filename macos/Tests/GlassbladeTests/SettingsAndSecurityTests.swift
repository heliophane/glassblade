import AppKit
import Foundation
import SwiftUI
import Testing

@testable import Glassblade

@MainActor @Suite
struct SettingsAndSecurityTests {
    @Test func bubbleColorDefaultsToGreenAndPersistsAcrossReload() throws {
        let suite = "dev.glassblade.tests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let initial = AppPreferences(defaults: defaults)
        #expect(initial.outgoingBubbleColor == .green)

        initial.outgoingBubbleColor = .indigo
        let reloaded = AppPreferences(defaults: defaults)
        #expect(reloaded.outgoingBubbleColor == .indigo)

        reloaded.resetAppearance()
        #expect(reloaded.outgoingBubbleColor == .green)

        defaults.set("nonexistent-color", forKey: AppPreferences.outgoingBubbleColorKey)
        let fallback = AppPreferences(defaults: defaults)
        #expect(fallback.outgoingBubbleColor == .green)
    }

    @Test func decodesSecurityEventsRecoveryKeysAndFailures() throws {
        let payload = """
            {
              "kind": "security",
              "epoch": 4,
              "ready": true,
              "failed": false,
              "hasIdentity": true,
              "verified": false,
              "backupExists": true,
              "recoveryEnabled": false,
              "limited": true,
              "devices": [
                {"id": "DEV1", "name": "Mac", "verified": false, "signed": false, "current": true},
                {"id": "DEV2", "name": null, "verified": true, "signed": true, "current": false}
              ],
              "verification": {
                "flow": "tx-1",
                "otherUser": "@alice:example.org",
                "isSelf": true,
                "incoming": true,
                "phase": "emojis",
                "emojis": [
                  {"symbol": "🚀", "description": "Rocket"},
                  {"symbol": "🔑", "description": "Key"}
                ]
              }
            }
            """
        let event = try JSONDecoder().decode(BridgeEvent.self, from: Data(payload.utf8))
        guard case .security(let update) = event else {
            Issue.record("Expected security event")
            return
        }
        #expect(update.epoch == 4)
        #expect(update.ready)
        #expect(update.hasIdentity)
        #expect(!update.verified)
        #expect(update.backupExists)
        #expect(!update.recoveryEnabled)
        #expect(update.limited)
        #expect(update.devices.count == 2)
        #expect(update.devices[0].displayName == "Mac")
        #expect(update.devices[1].displayName == "DEV2")
        #expect(update.hasOtherSignedDevice)
        #expect(update.verification?.flow == "tx-1")
        #expect(update.verification?.isSelf == true)
        #expect(update.verification?.incoming == true)
        #expect(update.verification?.phase == .emojis)
        #expect(update.verification?.emojis.count == 2)

        for phase in ["requested", "waiting", "emojis", "confirmed", "done", "cancelled"] {
            let phasePayload = """
                {
                  "kind": "security",
                  "epoch": 1,
                  "ready": true,
                  "failed": false,
                  "hasIdentity": true,
                  "verified": false,
                  "backupExists": false,
                  "recoveryEnabled": false,
                  "limited": false,
                  "devices": [],
                  "verification": {
                    "flow": "f",
                    "otherUser": "@a:b",
                    "isSelf": true,
                    "incoming": false,
                    "phase": "\(phase)",
                    "emojis": []
                  }
                }
                """
            let decoded = try JSONDecoder().decode(BridgeEvent.self, from: Data(phasePayload.utf8))
            guard case .security(let state) = decoded else {
                Issue.record("Expected security event for phase \(phase)")
                return
            }
            #expect(state.verification?.phase.rawValue == phase)
        }

        let keyPayload = #"{"kind":"recoveryKey","epoch":4,"request":9,"key":"EsTx secret"}"#
        let keyEvent = try JSONDecoder().decode(BridgeEvent.self, from: Data(keyPayload.utf8))
        guard case .recoveryKey(let epoch, let ticket, let key) = keyEvent else {
            Issue.record("Expected recoveryKey event")
            return
        }
        #expect(epoch == 4)
        #expect(ticket == 9)
        #expect(key == "EsTx secret")

        for failureName in [
            "securityUnavailable", "securitySetup", "securityRecovery", "securityVerification",
            "securityNoSignedSession",
        ] {
            let errPayload = #"{"kind":"result","epoch":4,"request":1,"error":"\#(failureName)"}"#
            let errEvent = try JSONDecoder().decode(BridgeEvent.self, from: Data(errPayload.utf8))
            guard case .result(_, _, let failure) = errEvent else {
                Issue.record("Expected result event for \(failureName)")
                return
            }
            #expect(failure?.rawValue == failureName)
            #expect(failure?.description.isEmpty == false)
        }
    }

    @Test func securityEpochGatingBannerRulesAndClipboardClear() throws {
        let workspace = Workspace(rooms: SampleConversations.rooms(), epoch: 5)
        let stale = SecurityUpdate(
            epoch: 4, ready: true, failed: false, hasIdentity: true, verified: true,
            backupExists: true, recoveryEnabled: true, devices: [], limited: false,
            verification: nil)
        workspace.apply(stale)
        #expect(!workspace.security.verified)
        #expect(!workspace.showsVerificationBanner)

        workspace.applyRecoveryKey(4, 1, "stale-key")
        #expect(workspace.generatedRecoveryKey == nil)

        let unverified = SecurityUpdate(
            epoch: 5, ready: true, failed: false, hasIdentity: true, verified: false,
            backupExists: true, recoveryEnabled: false, devices: [], limited: false,
            verification: nil)
        workspace.apply(unverified)
        #expect(workspace.showsVerificationBanner)

        workspace.dismissVerificationBanner()
        #expect(!workspace.showsVerificationBanner)

        let incoming = SecurityUpdate(
            epoch: 5, ready: true, failed: false, hasIdentity: true, verified: false,
            backupExists: true, recoveryEnabled: false, devices: [], limited: false,
            verification: SecurityVerification(
                flow: "incoming-1", otherUser: "@you:example.org", isSelf: true, incoming: true,
                phase: .requested, emojis: []))
        workspace.apply(incoming)
        #expect(workspace.showsVerificationBanner)

        let verified = SecurityUpdate(
            epoch: 5, ready: true, failed: false, hasIdentity: true, verified: true,
            backupExists: true, recoveryEnabled: true, devices: [], limited: false,
            verification: nil)
        workspace.apply(verified)
        #expect(!workspace.showsVerificationBanner)

        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }

        workspace.applyRecoveryKey(5, 2, "EsTx generated key")
        #expect(workspace.generatedRecoveryKey == "EsTx generated key")
        board.clearContents()
        board.setString("different text", forType: .string)
        workspace.acknowledgeRecoveryKey(pasteboard: board)
        #expect(workspace.generatedRecoveryKey == nil)
        #expect(board.string(forType: .string) == "different text")

        workspace.applyRecoveryKey(5, 3, "EsTx generated key")
        board.clearContents()
        board.setString("EsTx generated key", forType: .string)
        workspace.acknowledgeRecoveryKey(pasteboard: board)
        #expect(workspace.generatedRecoveryKey == nil)
        #expect(board.string(forType: .string) == nil)
    }

    @Test func previewVerificationFlowTransitions() {
        let workspace = Workspace(rooms: SampleConversations.rooms())
        #expect(workspace.security.ready)
        #expect(!workspace.security.verified)

        workspace.verifySelf()
        #expect(workspace.visibleVerification?.phase == .emojis)
        #expect(workspace.visibleVerification?.emojis.count == 7)

        workspace.cancelVerification()
        #expect(workspace.visibleVerification == nil)
        #expect(workspace.verificationWasCancelled)

        workspace.verifySelf()
        workspace.confirmVerification()
        #expect(workspace.security.verified)
        #expect(workspace.visibleVerification?.phase == .done)

        workspace.dismissVerificationResult()
        #expect(workspace.visibleVerification == nil)
    }

    @Test func settingsViewRendersAppearanceAndEncryptionTabs() throws {
        _ = NSApplication.shared
        let session = MatrixSession(preview: true)
        let suite = "dev.glassblade.render.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = AppPreferences(defaults: defaults)

        for tab in [SettingsTab.appearance, .encryption] {
            preferences.selectedSettingsTab = tab
            let host = NSHostingView(
                rootView: SettingsView(session: session, preferences: preferences))
            host.frame = NSRect(x: 0, y: 0, width: 540, height: 480)
            host.layoutSubtreeIfNeeded()
            #expect(host.fittingSize.width >= 540)
            #expect(host.fittingSize.height >= 480)
        }
    }
}

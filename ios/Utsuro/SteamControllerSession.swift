import Foundation
import Combine

extension Notification.Name {
    static let utsuroSteamGuidePressed = Notification.Name("utsuroSteamGuidePressed")
}

/// Manages 2026 Steam Controller BLE connections via SteamControllerKit and forwards
/// gamepad state to Utsuro's dedicated Steam pad slot (independent of VirtualPad).
final class SteamControllerSession: ObservableObject {
    static let shared = SteamControllerSession()

    @Published private(set) var connectedControllers: [String] = []

    var hasController: Bool { !connectedControllers.isEmpty }

    private let center = SteamControllerCenter()
    private var started = false
    private var guideWasPressed = false

    private init() {}

    func start() {
        guard !started else { return }
        started = true

        center.publishExtendedGamepad = false
        center.onControllersChange = { [weak self] controllers in
            self?.handleControllersChange(controllers)
        }
        center.onGamepadState = { [weak self] controller in
            self?.handleGamepadState(controller)
        }
        center.start()
        UtsuroLog.log("input", "SteamControllerKit started")
    }

    private func handleControllersChange(_ controllers: [SteamController]) {
        let names = controllers.map { $0.name.isEmpty ? "Steam Controller" : $0.name }
        connectedControllers = names
        if controllers.isEmpty {
            guideWasPressed = false
            utsuro_ios_set_steam_pad(false, 0, 0, 0, 0, 0, 0, 0)
            UtsuroLog.log("input", "Steam Controller disconnected")
        } else if let primary = controllers.first {
            UtsuroLog.log("input", "Steam Controller connected: \(names.joined(separator: ", "))")
            pushState(primary.state)
        }
    }

    private func handleGamepadState(_ controller: SteamController) {
        if let primary = center.controllers.first, primary.id != controller.id {
            return
        }
        pushState(controller.state)
    }

    private func pushState(_ state: SteamGamepadState) {
        let guideDown = state.isPressed(.guide)
        if guideDown && !guideWasPressed {
            NotificationCenter.default.post(name: .utsuroSteamGuidePressed, object: nil)
        }
        guideWasPressed = guideDown

        // Windows.Xbox.Input.GamepadButtons bits (matching src/host/input.h)
        var buttons: UInt32 = 0
        if state.isPressed(.menu)        { buttons |= 0x4 }
        if state.isPressed(.view)        { buttons |= 0x8 }
        if state.isPressed(.south)       { buttons |= 0x10 }
        if state.isPressed(.east)        { buttons |= 0x20 }
        if state.isPressed(.west)        { buttons |= 0x40 }
        if state.isPressed(.north)       { buttons |= 0x80 }
        if state.isPressed(.dpadUp)      { buttons |= 0x100 }
        if state.isPressed(.dpadDown)    { buttons |= 0x200 }
        if state.isPressed(.dpadLeft)    { buttons |= 0x400 }
        if state.isPressed(.dpadRight)   { buttons |= 0x800 }
        if state.isPressed(.leftBumper)  { buttons |= 0x1000 }
        if state.isPressed(.rightBumper) { buttons |= 0x2000 }
        if state.isPressed(.leftStick)   { buttons |= 0x4000 }
        if state.isPressed(.rightStick)  { buttons |= 0x8000 }

        utsuro_ios_set_steam_pad(
            true,
            buttons,
            state.leftStick.x,
            state.leftStick.y,
            state.rightStick.x,
            state.rightStick.y,
            state.leftTrigger,
            state.rightTrigger
        )
    }
}

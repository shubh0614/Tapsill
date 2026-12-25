import Foundation

@objc private protocol KeyboardBrightnessClientMethods {
    @objc(copyKeyboardBacklightIDs) func backlightIDs() -> Unmanaged<NSArray>?
    @objc(brightnessForKeyboard:) func brightness(forKeyboard id: UInt64) -> Float
    @objc(setBrightness:forKeyboard:) func setBrightness(_ value: Float, forKeyboard id: UInt64) -> Bool
}

enum KeyboardLightController {
    private static let client: (methods: KeyboardBrightnessClientMethods, keyboard: UInt64)? = {
        guard dlopen("/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness", RTLD_LAZY) != nil,
              let type = NSClassFromString("KeyboardBrightnessClient") as? NSObject.Type else { return nil }
        let object = type.init()
        for name in ["copyKeyboardBacklightIDs", "brightnessForKeyboard:", "setBrightness:forKeyboard:"]
        where !object.responds(to: NSSelectorFromString(name)) { return nil }
        let methods = unsafeBitCast(object, to: KeyboardBrightnessClientMethods.self)
        guard let id = (methods.backlightIDs()?.takeRetainedValue().firstObject as? NSNumber)?.uint64Value else { return nil }
        return (methods, id)
    }()

    static var brightness: Float? { client.map { $0.methods.brightness(forKeyboard: $0.keyboard) } }

    @discardableResult
    static func setBrightness(_ value: Float) -> Bool {
        client.map { $0.methods.setBrightness(value, forKeyboard: $0.keyboard) } ?? false
    }
}

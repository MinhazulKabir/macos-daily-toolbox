import Cocoa
import InputMethodKit

let bundleID = Bundle.main.bundleIdentifier ?? "com.avro.inputmethod.AvroMac"
let connectionName = (Bundle.main.object(forInfoDictionaryKey: "InputMethodConnectionName") as? String)
    ?? "AvroMac_Connection"

guard let server = IMKServer(name: connectionName, bundleIdentifier: bundleID) else {
    NSLog("AvroMac: Failed to initialize IMKServer (name=%@, bundleID=%@).", connectionName, bundleID)
    exit(1)
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
withExtendedLifetime(server) {
    app.run()
}

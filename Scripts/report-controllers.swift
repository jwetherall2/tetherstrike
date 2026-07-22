import Foundation
import GameController

GCController.startWirelessControllerDiscovery(completionHandler: nil)
RunLoop.current.run(until: Date().addingTimeInterval(2))
let controllers = GCController.controllers()
print("Detected controllers: \(controllers.count)")
for (index, controller) in controllers.enumerated() {
    let profile = controller.extendedGamepad == nil ? "not Extended-profile" : "Extended-profile"
    let name = controller.vendorName ?? controller.productCategory
    print("- \(index + 1): \(name) — \(profile)")
}
GCController.stopWirelessControllerDiscovery()

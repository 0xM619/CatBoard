import Foundation
import IOKit.hid

enum Hardware {
  static func candidates(_ usage: Int) -> [IOHIDDevice] {
    let manager = IOHIDManagerCreate(nil, 0)
    IOHIDManagerSetDeviceMatching(
      manager, ["PrimaryUsagePage": 1, "PrimaryUsage": usage] as CFDictionary)
    let devices = IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice> ?? []
    return devices.filter { device in
      func property(_ key: String) -> Any? { IOHIDDeviceGetProperty(device, key as CFString) }
      return property("Built-In") as? Bool == true
        && property("Product") as? String == "Apple Internal Keyboard / Trackpad"
        && property("Transport") as? String == "FIFO" && property("PrimaryUsagePage") as? Int == 1
        && property("PrimaryUsage") as? Int == usage
        && IOObjectConformsTo(IOHIDDeviceGetService(device), "AppleHIDTransportHIDDevice") != 0
    }
  }
  static let exclusive = IOOptionBits(kIOHIDOptionsTypeSeizeDevice)
}

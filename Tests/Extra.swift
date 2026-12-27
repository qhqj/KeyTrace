import Foundation

func extraTests() throws {
  var state = DeviceState()
  let one = DeviceState.group(vendor: 1, product: 123, transport: "USB", keyboard: true)!
  let two = DeviceState.group(vendor: 1, product: 123, transport: "Bluetooth", keyboard: true)!
  precondition(
    one != two
      && DeviceState.group(vendor: 1, product: 2, transport: "Virtual", keyboard: true) == nil)
  state.devices = [1: one, 2: two]
  state.set(1, physical: 1, down: true)
  precondition(state.press(1) == one)
  state.set(1, physical: 1, down: false)
  precondition(state.release(1) == one)
  state.set(55, physical: 1, down: true)
  state.set(55, physical: 2, down: true)
  precondition(state.press(55) == "merged")
  state.clear()
  precondition(
    state.press(0) == "merged" && DeviceState.usage[225] == 56 && DeviceState.usage[229] == 60)
  print("PASS HID ambiguity, virtual exclusion and disconnect")
}

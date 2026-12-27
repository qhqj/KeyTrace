import AppKit
import Darwin

/// Runs from the optimized QA bundle with a status item, no window and no registered event tap.
@MainActor final class Bench {
  let model: Model
  let adapter: InputMonitor
  var tick = 0
  var secureMotion = 0, securePress = 0
  var timer: Timer?
  private var cpu = 0.0
  private var start = 0.0
  private let motion = CGEvent(
    mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: .zero, mouseButton: .left)!
  private let key = CGEvent(keyboardEventSource: nil, virtualKey: 3, keyDown: true)!
  init(_ model: Model) {
    self.model = model
    adapter = InputMonitor(model.counter)
    motion.setIntegerValueField(.mouseEventDeltaX, value: 3)
    motion.setIntegerValueField(.mouseEventDeltaY, value: 4)
    key.setIntegerValueField(.keyboardEventKeycode, value: 3)
    key.flags = []
    precondition(
      motion.getIntegerValueField(.mouseEventDeltaX) == 3
        && motion.getIntegerValueField(.mouseEventDeltaY) == 4)
    precondition(key.getIntegerValueField(.keyboardEventKeycode) == 3)
  }
  func sample(_ note: String) {
    var usage = rusage()
    getrusage(RUSAGE_SELF, &usage)
    let total =
      Double(usage.ru_utime.tv_sec + usage.ru_stime.tv_sec)
      + Double(usage.ru_utime.tv_usec + usage.ru_stime.tv_usec) / 1e6
    let now = ProcessInfo.processInfo.systemUptime
    if start > 0 {
      print(
        String(
          format: "%@ %.3f s, CPU %.4f%%, peak RSS %.2f MiB", note, now - start,
          (total - cpu) / (now - start) * 100, Double(usage.ru_maxrss) / 1_048_576))
    }
    cpu = total
    start = now
    fflush(stdout)
  }
  func run() {
    model.welcome = false
    model.running = true
    model.counter.gate(consent: true, authorized: true)
    model.visibility(window: false, panel: false)
    DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [self] in
      sample("start")
      DispatchQueue.main.asyncAfter(deadline: .now() + 60) { [self] in
        sample("idle")
        timer = Timer.scheduledTimer(withTimeInterval: 0.008, repeats: true) { [self] _ in
          MainActor.assumeIsolated {
            if !adapter.synthetic(.mouseMoved, motion) { secureMotion += 1 }
            if tick % 25 == 0 {
              if !adapter.synthetic(.keyDown, key) { securePress += 1 }
              adapter.synthetic(.keyUp, key)
            }
            tick += 1
          }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 60) { [self] in
          timer?.invalidate()
          model.save()
          sample("synthetic")
          let rows = try! model.store.rows()
          let presses = rows.reduce(0) { $0 + $1.totals.presses }
          let points = rows.reduce(0.0) { $0 + $1.totals.distance }
          print("motion events \(tick), presses \(presses), points \(points)")
          print("Secure Input excluded", secureMotion, "motions and", securePress, "presses")
          fflush(stdout)
          precondition(
            presses > 0 && presses + securePress == (tick + 24) / 25
              && points == Double((tick - secureMotion) * 5))
          model.running = false
          NSApp.terminate(nil)
        }
      }
    }
  }
}

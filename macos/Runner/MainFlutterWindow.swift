import ImageIO
import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    let icons = FlutterMethodChannel(name: "diskwisp/icons", binaryMessenger: flutterViewController.engine.binaryMessenger)
    icons.setMethodCallHandler { call, reply in
      let workspace = NSWorkspace.shared
      if call.method == "names", let ids = call.arguments as? [String] {
        var names = [String:String]()
        for id in ids {
          if let url = workspace.urlForApplication(withBundleIdentifier: id) {
            names[id] = (FileManager.default.displayName(atPath: url.path) as NSString).deletingPathExtension
          }
        }
        reply(names)
        return
      }
      let icon: NSImage
      if call.method == "process", let pid = call.arguments as? NSNumber,
         let image = NSRunningApplication(processIdentifier: pid.int32Value)?.icon {
        icon = image
      } else if call.method == "file", let path = call.arguments as? String,
                path.hasPrefix("/") {
        let parts = (path as NSString).pathComponents
        if let index = parts.firstIndex(where: { $0.hasSuffix(".app") }) {
          icon = workspace.icon(forFile: NSString.path(withComponents: Array(parts[...index])))
        } else {
          let roots = ["Containers", "Caches", "Logs", "Application Support"]
          let name = parts.last ?? ""
          var identifier = name
          if let pos = parts.firstIndex(where: { roots.contains($0) }), pos + 1 < parts.count {
            identifier = parts[pos+1]
          }
          if identifier.contains("."), let url = workspace.urlForApplication(withBundleIdentifier: identifier) {
            icon = workspace.icon(forFile: url.path)
          } else if path.contains("/Library/Developer/Xcode/"),
                    let url = workspace.urlForApplication(withBundleIdentifier: "com.apple.dt.Xcode") {
            icon = workspace.icon(forFile: url.path)
          } else if roots.contains(where: { path.contains("/" + $0 + "/") }),
                    FileManager.default.fileExists(atPath: "/Applications/" + identifier + ".app") {
            icon = workspace.icon(forFile: "/Applications/" + identifier + ".app")
          } else {
            reply(nil)
            return
          }
        }
      } else {
        reply(nil)
        return
      }
      let image = NSImage(size: NSSize(width: 48, height: 48))
      image.lockFocus()
      icon.draw(in: NSRect(x: 0, y: 0, width: 48, height: 48))
      image.unlockFocus()
      guard let data = image.tiffRepresentation,
            let png = NSBitmapImageRep(data: data)?.representation(using: .png, properties: [:]) else {
        reply(nil)
        return
      }
      reply(FlutterStandardTypedData(bytes: png))
    }

    let system = FlutterMethodChannel(name: "diskwisp/system", binaryMessenger: flutterViewController.engine.binaryMessenger)
    system.setMethodCallHandler { call, reply in
      switch call.method {
      case "usage":
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        var cpu = host_cpu_load_info()
        var vm = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout.size(ofValue: cpu) / MemoryLayout<integer_t>.size)
        let cpuResult = withUnsafeMutablePointer(to: &cpu) { ptr in
          ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
            host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count)
          }
        }
        count = mach_msg_type_number_t(MemoryLayout.size(ofValue: vm) / MemoryLayout<integer_t>.size)
        let vmResult = withUnsafeMutablePointer(to: &vm) { ptr in
          ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
            host_statistics64(host, HOST_VM_INFO64, $0, &count)
          }
        }
        guard cpuResult == KERN_SUCCESS, vmResult == KERN_SUCCESS else { reply(nil); return }
        let ticks = cpu.cpu_ticks
        // 排除文件缓存和可清除页，用匿名、压缩及有线页估算内存占用。
        let pages = Int64(vm.internal_page_count) - Int64(vm.purgeable_count) + Int64(vm.wire_count) + Int64(vm.compressor_page_count)
        let total = Int64(ticks.0) + Int64(ticks.1) + Int64(ticks.2) + Int64(ticks.3)
        reply([total, Int64(ticks.2), pages * Int64(vm_kernel_page_size), Int64(ProcessInfo.processInfo.physicalMemory)])
      case "thumbnail":
        guard let path = call.arguments as? String else { reply(nil); return }
        DispatchQueue.global(qos: .utility).async {
          let bytes: Data? = autoreleasepool {
            guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
                  let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceThumbnailMaxPixelSize: 360
                  ] as CFDictionary) else { return nil }
            return NSBitmapImageRep(cgImage: image).representation(using: .jpeg, properties: [:])
          }
          DispatchQueue.main.async { reply(bytes.map { FlutterStandardTypedData(bytes: $0) }) }
        }
      default: reply(FlutterMethodNotImplemented)
      }
    }

    super.awakeFromNib()
    self.title = "DiskWisp"
    self.minSize = NSSize(width: 850, height: 610)
    self.setContentSize(NSSize(width: 1120, height: 740))
    self.center()
  }
}

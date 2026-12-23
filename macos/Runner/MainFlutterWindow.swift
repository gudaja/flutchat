import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)
    DesktopChannel.register(with: flutterViewController.engine.binaryMessenger)
    BackupChannel.register(with: flutterViewController.engine.binaryMessenger)

    super.awakeFromNib()
  }
}

/// Kanał flutchat/desktop (lib/src/desktop/desktop_channel.dart): podskok ikony
/// w doku i plakietka z licznikiem nieprzeczytanych.
enum DesktopChannel {
  static func register(with messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "flutchat/desktop", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "trayAvailable":
        result(true)
      case "requestAttention":
        if !NSApp.isActive {
          NSApp.requestUserAttention(.informationalRequest)
        }
        result(nil)
      case "setBadgeLabel":
        let label = (call.arguments as? [String: Any])?["label"] as? String ?? ""
        NSApp.dockTile.badgeLabel = label.isEmpty ? nil : label
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}

/// Kanał flutchat/backup (lib/src/media/backup_exclusion.dart): katalog kopii plików
/// archiwum poza Time Machine.
enum BackupChannel {
  static func register(with messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "flutchat/backup", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      guard call.method == "exclude",
        let path = (call.arguments as? [String: Any])?["path"] as? String
      else {
        result(FlutterMethodNotImplemented)
        return
      }
      var url = URL(fileURLWithPath: path, isDirectory: true)
      var values = URLResourceValues()
      values.isExcludedFromBackup = true
      do {
        try url.setResourceValues(values)
        result(nil)
      } catch {
        result(FlutterError(code: "backup", message: error.localizedDescription, details: nil))
      }
    }
  }
}

import Combine
import CoreLocation
import CoreWLAN
import Foundation

struct WiFiReading: Equatable {
    var ssid: String
    var channel: String
    var strength: String
    var quality: WiFiQuality
}

enum WiFiQuality: Equatable {
    case unknown
    case strong
    case fair
    case weak
    case off

    var title: String {
        switch self {
        case .unknown: return ""
        case .strong: return "强"
        case .fair: return "中"
        case .weak: return "弱"
        case .off: return ""
        }
    }
}

final class WiFiMonitor: ObservableObject {
    @Published private(set) var reading = WiFiReading(
        ssid: "正在读取 Wi-Fi…",
        channel: "信道 —",
        strength: "—",
        quality: .unknown
    )

    private var timer: Timer?
    private let location = CLLocationManager()
    private var askedForLocation = false

    func start() {
        location.delegate = LocationDelegate.shared
        refresh()
        let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
            self?.refresh()
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    func refresh() {
        guard let interface = CWWiFiClient.shared().interface() else {
            reading = WiFiReading(ssid: "没有 Wi-Fi 接口", channel: "信道 —", strength: "—", quality: .off)
            return
        }
        guard interface.powerOn() else {
            reading = WiFiReading(ssid: "Wi-Fi 已关闭", channel: "信道 —", strength: "—", quality: .off)
            return
        }

        let ssid = interface.ssid()?.trimmingCharacters(in: .whitespacesAndNewlines)
        let rssi = interface.rssiValue()
        let channel = interface.wlanChannel()
        let associated = channel != nil && rssi != 0
        guard associated else {
            reading = WiFiReading(ssid: "未连接 Wi-Fi", channel: "信道 —", strength: "—", quality: .off)
            return
        }

        if ssid == nil || ssid?.isEmpty == true {
            requestLocationIfNeeded()
        }

        let quality = Self.quality(for: rssi)
        reading = WiFiReading(
            ssid: (ssid?.isEmpty == false ? ssid! : "名称需允许定位"),
            channel: Self.channelText(channel),
            strength: "\(rssi) dBm",
            quality: quality
        )
    }

    private func requestLocationIfNeeded() {
        guard !askedForLocation else { return }
        askedForLocation = true
        location.requestWhenInUseAuthorization()
    }

    private static func quality(for rssi: Int) -> WiFiQuality {
        if rssi >= -55 { return .strong }
        if rssi >= -70 { return .fair }
        return .weak
    }

    private static func channelText(_ channel: CWChannel?) -> String {
        guard let channel else { return "信道 —" }
        var band = ""
        switch channel.channelBand {
        case .band2GHz: band = " · 2.4 GHz"
        case .band5GHz: band = " · 5 GHz"
        case .band6GHz: band = " · 6 GHz"
        default: break
        }
        return "信道 \(channel.channelNumber)\(band)"
    }
}

private final class LocationDelegate: NSObject, CLLocationManagerDelegate {
    static let shared = LocationDelegate()
}

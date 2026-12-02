import Combine
import CoreLocation
import Darwin
import Foundation
import Network

struct PublicIPLookup: Equatable {
    var ip: String
    var place: String
    var latitude: Double?
    var longitude: Double?
}

final class PublicIPMonitor: ObservableObject {
    @Published private(set) var address = "正在获取公网 IP…"
    @Published private(set) var place = ""

    private var timer: Timer?
    private let pathMonitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "local.dockman.public-ip")
    private var task: URLSessionDataTask?
    private let session: URLSession
    private var geocoder = CLGeocoder()
    private var lookupToken = 0
    private var sawAddress = false

    init() {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 6
        config.timeoutIntervalForResource = 8
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.waitsForConnectivity = false
        session = URLSession(configuration: config)
    }

    func start() {
        pathMonitor.pathUpdateHandler = { [weak self] path in
            guard path.status == .satisfied else {
                DispatchQueue.main.async {
                    guard let self, !self.sawAddress else { return }
                    self.address = "公网 IP 不可用"
                }
                return
            }
            self?.refresh()
        }
        pathMonitor.start(queue: queue)
        let timer = Timer(timeInterval: 60, repeats: true) { [weak self] _ in
            self?.refresh()
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        refresh()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        pathMonitor.cancel()
        task?.cancel()
        task = nil
        geocoder.cancelGeocode()
    }

    func refresh() {
        task?.cancel()
        guard let url = URL(string: "https://ipinfo.io/json") else { return }
        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let task = session.dataTask(with: request) { [weak self] data, _, _ in
            let lookup = data.flatMap(Self.lookup(from:))
            DispatchQueue.main.async {
                guard let self else { return }
                guard let lookup else {
                    if !self.sawAddress {
                        self.address = "公网 IP 获取失败"
                        self.place = ""
                    }
                    return
                }
                self.lookupToken += 1
                let token = self.lookupToken
                self.address = lookup.ip
                self.place = lookup.place
                self.sawAddress = true
                self.refinePlace(lookup, token: token)
            }
        }
        self.task = task
        task.resume()
    }

    private func refinePlace(_ lookup: PublicIPLookup, token: Int) {
        guard let latitude = lookup.latitude, let longitude = lookup.longitude else { return }
        geocoder.cancelGeocode()
        let location = CLLocation(latitude: latitude, longitude: longitude)
        geocoder.reverseGeocodeLocation(location, preferredLocale: Locale(identifier: "zh-Hans")) { [weak self] marks, _ in
            let refined = marks?.first.flatMap(Self.place(from:)) ?? ""
            DispatchQueue.main.async {
                guard let self, self.lookupToken == token, !refined.isEmpty else { return }
                self.place = refined
            }
        }
    }

    static func lookup(from data: Data) -> PublicIPLookup? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let ip = cleaned(object["ip"] as? String),
              isIPAddress(ip) else {
            return nil
        }
        let coordinates = coordinates(from: object["loc"] as? String)
        return PublicIPLookup(
            ip: ip,
            place: place(country: object["country"] as? String, region: object["region"] as? String, city: object["city"] as? String),
            latitude: coordinates?.latitude,
            longitude: coordinates?.longitude
        )
    }

    static func place(country: String?, region: String?, city: String?) -> String {
        var parts: [String] = []
        if let country = cleaned(country) {
            parts.append(countryNames[country] ?? country)
        }
        if let region = cleaned(region), region != parts.last {
            parts.append(region)
        }
        if let city = cleaned(city), city != parts.last {
            parts.append(city)
        }
        return parts.joined(separator: " · ")
    }

    static func place(from placemark: CLPlacemark) -> String {
        place(
            country: placemark.country,
            region: placemark.administrativeArea,
            city: placemark.locality
        )
    }

    private static func coordinates(from loc: String?) -> (latitude: Double, longitude: Double)? {
        guard let loc else { return nil }
        let parts = loc.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        guard parts.count == 2, let latitude = Double(parts[0]), let longitude = Double(parts[1]),
              abs(latitude) <= 90, abs(longitude) <= 180 else {
            return nil
        }
        return (latitude, longitude)
    }

    private static func cleaned(_ text: String?) -> String? {
        guard let text else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static let countryNames = [
        "CN": "中国", "HK": "中国香港", "MO": "中国澳门", "TW": "中国台湾",
        "JP": "日本", "KR": "韩国", "SG": "新加坡", "US": "美国", "GB": "英国",
        "DE": "德国", "FR": "法国", "AU": "澳大利亚", "CA": "加拿大", "IN": "印度",
        "RU": "俄罗斯", "TH": "泰国", "VN": "越南", "MY": "马来西亚", "ID": "印度尼西亚",
        "PH": "菲律宾", "NL": "荷兰", "IT": "意大利"
    ]

    static func isIPAddress(_ text: String) -> Bool {
        var v4 = in_addr()
        var v6 = in6_addr()
        return text.withCString { inet_pton(AF_INET, $0, &v4) == 1 }
            || text.withCString { inet_pton(AF_INET6, $0, &v6) == 1 }
    }

    static func selfTest() -> String? {
        if !isIPAddress("183.2.172.177") { return "ipv4 rejected" }
        if !isIPAddress("2001:db8::1") { return "ipv6 rejected" }
        if isIPAddress("not-an-ip") { return "junk accepted" }
        if isIPAddress("183.2.172.177 ") { return "padded address accepted" }
        let sample = Data("""
        {"ip":"183.34.164.212","city":"Guangzhou","region":"Guangdong","country":"CN","loc":"23.1167,113.2500"}
        """.utf8)
        guard let parsed = lookup(from: sample) else { return "ipinfo json rejected" }
        if parsed.ip != "183.34.164.212" { return "ip mismatch" }
        if parsed.place != "中国 · Guangdong · Guangzhou" { return "place mismatch \(parsed.place)" }
        guard let latitude = parsed.latitude, let longitude = parsed.longitude,
              abs(latitude - 23.1167) < 0.0001, abs(longitude - 113.2500) < 0.0001 else {
            return "coordinates mismatch"
        }
        if lookup(from: Data("{\"city\":\"Guangzhou\"}".utf8)) != nil { return "missing ip accepted" }
        return nil
    }
}

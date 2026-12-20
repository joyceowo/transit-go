import SwiftUI
import WidgetKit

private var transitLive: Bool {
  let flags = Bundle.main.object(forInfoDictionaryKey: "TransitMode") as? String ?? ""
  let modes = flags.split(separator: ",").compactMap { flag -> String? in
    guard let bytes = Data(base64Encoded: String(flag)),
          let value = String(data: bytes, encoding: .utf8),
          value.hasPrefix("DATA_MODE=") else { return nil }
    return value
  }
  return modes == ["DATA_MODE=live"]
}

struct StopEntry: TimelineEntry {
  let date: Date
  let title: String
  let eta: String
  let stamp: String
}

struct StopProvider: TimelineProvider {
  func placeholder(in context: Context) -> StopEntry {
    StopEntry(date: Date(), title: "搭搭虎 · 公車到站", eta: "請從即時看板選擇站牌", stamp: "")
  }

  func getSnapshot(in context: Context, completion: @escaping (StopEntry) -> Void) {
    completion(placeholder(in: context))
  }

  func getTimeline(in context: Context, completion: @escaping (Timeline<StopEntry>) -> Void) {
    guard transitLive,
          let name = Bundle.main.object(forInfoDictionaryKey: "TransitGroup") as? String,
          let group = UserDefaults(suiteName: name),
          let stop = group.dictionary(forKey: "selection"),
          let title = stop["title"] as? String, let path = stop["url"] as? String,
          let url = URL(string: path), url.scheme == "https" || (url.scheme == "http" && url.host == "localhost")
    else {
      completion(Timeline(entries: [placeholder(in: context)], policy: .never))
      return
    }
    func publish(_ text: String, _ stamp: String = "", after: TimeInterval = 1800) {
      if group.dictionary(forKey: "selection")?["stop"] as? String != stop["stop"] as? String {
        completion(Timeline(entries: [placeholder(in: context)], policy: .atEnd))
        return
      }
      let now = Date()
      let entry = StopEntry(date: now, title: title, eta: text, stamp: stamp)
      completion(Timeline(entries: [entry], policy: .after(now.addingTimeInterval(after))))
    }
    URLSession.shared.dataTask(with: URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8)) {
      data, response, _ in
      guard let http = response as? HTTPURLResponse else { publish("暫時無法更新"); return }
      if http.statusCode == 429 {
        let seconds = Double(http.value(forHTTPHeaderField: "Retry-After") ?? "") ?? 60
        publish("額度已滿，稍後再試", after: max(1800, seconds))
        return
      }
      guard http.statusCode == 200, let data = data,
            let board = try? JSONDecoder().decode(Board.self, from: data),
            board.source == "Tdx", let row = board.stops.first(where: { $0.matches(stop) }),
            let fetched = Self.date(board.fetched), let calculated = Self.date(board.calculatedAt)
      else { publish("暫時無法更新"); return }
      let cached = board.fallback == true || row.status == "CACHED"
      publish(row.label(calculated), Self.clock(fetched) + (cached ? " 快取" : " 更新"))
    }.resume()
  }

  static func date(_ text: String) -> Date? {
    let parser = ISO8601DateFormatter()
    if let date = parser.date(from: text) { return date }
    parser.formatOptions.insert(.withFractionalSeconds)
    return parser.date(from: text)
  }

  static func clock(_ date: Date) -> String {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.timeZone = TimeZone(identifier: "Asia/Taipei")
    f.dateFormat = "MM/dd HH:mm"
    return f.string(from: date)
  }
}

private struct Board: Decodable {
  let source, fetched, calculatedAt: String
  let fallback: Bool?
  let stops: [Stop]
}

private struct Stop: Decodable {
  let stopUid, pattern, status: String
  let direction, seq: Int
  let etaSeconds: Int?

  func matches(_ selection: [String: Any]) -> Bool {
    stopUid == selection["uid"] as? String && pattern == selection["pattern"] as? String &&
      direction == selection["direction"] as? Int && seq == selection["seq"] as? Int
  }

  func label(_ calculated: Date) -> String {
    switch status {
    case "SERVICE_ENDED": return "末班車已過"
    case "NO_SERVICE": return "今日未營運"
    case "SKIPPED": return "交管不停靠"
    case "NOT_DEPARTED": return "尚未發車"
    case "STALE": return "資料延遲"
    case "OK", "CACHED":
      guard let seconds = etaSeconds, seconds >= 0 else { return "無預估" }
      return "預估 " + StopProvider.clock(calculated.addingTimeInterval(Double(seconds)))
    default: return "無預估"
    }
  }
}

@main
struct GreenWayStop: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "GreenWayStop", provider: StopProvider()) { entry in
      let panel = VStack(alignment: .leading, spacing: 6) {
        Text(entry.title).font(.subheadline).lineLimit(2)
        Text(entry.eta).font(.headline).minimumScaleFactor(0.75)
        Text(entry.stamp).font(.caption).foregroundColor(.secondary)
      }.frame(maxWidth: .infinity, alignment: .leading)
        .widgetURL(URL(string: "greenway://stop"))
      if #available(iOS 17.0, *) {
        panel.containerBackground(for: .widget) { Color.teal.opacity(0.12) }
      } else {
        panel.padding()
      }
    }
    .configurationDisplayName("搭搭虎公車到站")
    .description("在即時看板點選站牌，查看到站預估與更新時間。")
    .supportedFamilies([.systemSmall, .systemMedium])
  }
}

import SwiftUI
import AppKit

@main
struct prayertimeApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        Settings {
            EmptyView() // No window, just menu bar
        }
    }
}

class AppDelegate: NSObject, NSApplicationDelegate {
    var statusItem: NSStatusItem?
    var prayerTimes: [String: String] = [:]
    var nextPrayer: (name: String, time: Date)? // Stores the next prayer name & time
    var countdownTimer: Timer?

    let requiredPrayers: [String] = ["Fajr", "Sunrise", "Dhuhr", "Asr", "Maghrib", "Isha"]

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupStatusItem()
        fetchPrayerTimes()
    }

    func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        
        if let button = statusItem?.button {
            button.title = "Loading..."
        }

        updateMenu()
    }

    func updateMenu() {
        let menu = NSMenu()

        // Display countdown at the top
        if let nextPrayer = nextPrayer {
            let titleItem = NSMenuItem(title: "\(nextPrayer.name) in \(formattedCountdown(to: nextPrayer.time))", action: nil, keyEquivalent: "")
            menu.addItem(titleItem)
            menu.addItem(NSMenuItem.separator())
        }

        // Show prayer times in chronological order
        let sortedPrayerTimes = getSortedPrayerTimes()
        for (prayer, time) in sortedPrayerTimes {
            let prayerItem = NSMenuItem(title: "\(prayer): \(time)", action: nil, keyEquivalent: "")
            menu.addItem(prayerItem)
        }

        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "Refresh", action: #selector(fetchPrayerTimes), keyEquivalent: "r"))
        menu.addItem(NSMenuItem(title: "Quit", action: #selector(quit), keyEquivalent: "q"))

        statusItem?.menu = menu
    }

    func updateStatusBarTitle() {
        guard let nextPrayer = nextPrayer else {
            statusItem?.button?.title = "No upcoming prayers"
            return
        }

        let now = Date()
        let timeRemaining = Int(nextPrayer.time.timeIntervalSince(now))

        if timeRemaining <= 0 {
            // Prayer time has passed, move to next
            fetchPrayerTimes() // Triggers full re-check (today or tomorrow)
            return
        }

        statusItem?.button?.title = "\(nextPrayer.name) in \(formattedCountdown(to: nextPrayer.time))"
        updateMenu() // Update menu with new times
    }


    @objc func fetchPrayerTimes(forTomorrow: Bool = false) {
        let formatter = DateFormatter()
        formatter.dateFormat = "dd-MM-yyyy"
        let dateString = formatter.string(from: forTomorrow ? Calendar.current.date(byAdding: .day, value: 1, to: Date())! : Date())

        let url = URL(string: "https://api.aladhan.com/v1/timings/\(dateString)?latitude=40.92723845930287&longitude=29.282146434679106&method=13")!
        
        let task = URLSession.shared.dataTask(with: url) { data, response, error in
            guard let data = data, error == nil else { return }

            do {
                let json = try JSONSerialization.jsonObject(with: data, options: []) as? [String: Any]
                if let data = json?["data"] as? [String: Any],
                   let timings = data["timings"] as? [String: String] {

                    DispatchQueue.main.async {
                        self.prayerTimes = timings.filter { self.requiredPrayers.contains($0.key) }
                        self.updateNextPrayerTime(forTomorrow: forTomorrow)
                    }
                }
            } catch {
                print("Error parsing JSON: \(error)")
            }
        }
        task.resume()
    }

    func updateNextPrayerTime(forTomorrow: Bool = false) {
        let now = Date()
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        formatter.timeZone = TimeZone.current

        let sortedTimes = getSortedPrayerTimes()
            .compactMap { (prayer, timeString) -> (name: String, time: Date)? in
                if let time = formatter.date(from: timeString) {
                    let calendar = Calendar.current
                    //let nowComponents = calendar.dateComponents([.year, .month, .day], from: now)
                    let dayOffset = forTomorrow ? 1 : 0
                    let prayerTime = calendar.date(bySettingHour: calendar.component(.hour, from: time),
                                                   minute: calendar.component(.minute, from: time),
                                                   second: 0,
                                                   of: Calendar.current.date(byAdding: .day, value: dayOffset, to: now)!)!
                    return (prayer, prayerTime)
                }
                return nil
            }
            .filter { $0.time > now } // Keep only future prayer times

        if let next = sortedTimes.first {
            nextPrayer = next
            startCountdown()
        } else if !forTomorrow {
            // If past Isha, get tomorrow's Fajr
            fetchPrayerTimes(forTomorrow: true)
        } else {
            nextPrayer = nil
        }

        updateStatusBarTitle()
    }

    /// Sorts prayer times in chronological order
    func getSortedPrayerTimes() -> [(name: String, time: String)] {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        formatter.timeZone = TimeZone.current

        return prayerTimes
            .compactMap { (name, time) -> (name: String, time: String)? in
                return requiredPrayers.contains(name) ? (name, time) : nil
            }
            .sorted { (prayer1, prayer2) in
                guard let date1 = formatter.date(from: prayer1.time),
                      let date2 = formatter.date(from: prayer2.time) else { return false }
                return date1 < date2
            }
    }

    func formattedCountdown(to date: Date) -> String {
        let now = Date()
        let timeRemaining = Int(date.timeIntervalSince(now))

        if timeRemaining > 0 {
            let hours = timeRemaining / 3600
            let minutes = (timeRemaining % 3600) / 60
            return "\(hours):\(String(format: "%02d", minutes))"
        } else {
            return "Now"
        }
    }

    func startCountdown() {
        countdownTimer?.invalidate() // Stop any existing timer
        countdownTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { _ in
            self.updateStatusBarTitle()
        }
    }

    @objc func quit() {
        countdownTimer?.invalidate()
        NSApplication.shared.terminate(nil)
    }
}

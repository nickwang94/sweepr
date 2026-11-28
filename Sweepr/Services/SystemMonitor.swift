import Foundation
import Observation

struct MetricPoint: Identifiable {
    let date: Date
    let primary: Double
    let secondary: Double
    var id: Date { date }
}

/// Samples system metrics once per second and keeps up to 15 minutes of history.
@MainActor
@Observable
final class SystemMonitor {
    static let historyLimit = 15 * 60

    private(set) var cpuHistory: [MetricPoint] = []
    private(set) var memoryHistory: [MetricPoint] = []
    private(set) var diskHistory: [MetricPoint] = []
    private(set) var networkHistory: [MetricPoint] = []

    private(set) var cpuUser: Double = 0
    private(set) var cpuSystem: Double = 0
    private(set) var memory = SystemProbe.Memory()
    private(set) var pressure: SystemProbe.Pressure = .normal
    private(set) var diskRead: Double = 0
    private(set) var diskWrite: Double = 0
    private(set) var networkIn: Double = 0
    private(set) var networkOut: Double = 0
    private(set) var processes: [ProcessSample] = []
    private(set) var hasSample = false

    var cpuTotal: Double { cpuUser + cpuSystem }

    private var previousTicks: SystemProbe.CPUTicks?
    private var previousDisk: (read: UInt64, written: UInt64)?
    private var previousNetwork: [String: (received: UInt32, sent: UInt32)] = [:]
    private var previousDate: Date?
    private var timer: Timer?
    private var processTick = 0
    private var subscribers = 0
    private var processSubscribers = 0
    private let processProbe = ProcessProbe()
    private let processQueue = DispatchQueue(label: "sweepr.process-probe", qos: .utility)

    /// Screens call `start` on appear and `stop` on disappear; sampling runs while anyone is watching.
    func start(includeProcesses: Bool = false) {
        subscribers += 1
        if includeProcesses {
            processSubscribers += 1
            refreshProcesses()
        }
        guard timer == nil else { return }
        sample()
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.sample() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop(includeProcesses: Bool = false) {
        subscribers = max(0, subscribers - 1)
        if includeProcesses { processSubscribers = max(0, processSubscribers - 1) }
        if subscribers == 0 {
            timer?.invalidate()
            timer = nil
        }
    }

    private func sample() {
        let now = Date()
        let interval = previousDate.map { now.timeIntervalSince($0) } ?? 1
        previousDate = now

        if let ticks = SystemProbe.cpuTicks() {
            if let previous = previousTicks, ticks.total > previous.total {
                let total = Double(ticks.total - previous.total)
                cpuUser = Double((ticks.user &- previous.user) + (ticks.nice &- previous.nice)) / total
                cpuSystem = Double(ticks.system &- previous.system) / total
            }
            previousTicks = ticks
        }

        if let memory = SystemProbe.memory() { self.memory = memory }
        pressure = SystemProbe.memoryPressure()

        let disk = SystemProbe.diskBytes()
        if let previous = previousDisk, interval > 0 {
            diskRead = Double(disk.read &- previous.read) / interval
            diskWrite = Double(disk.written &- previous.written) / interval
            if disk.read < previous.read || disk.written < previous.written { diskRead = 0; diskWrite = 0 }
        }
        previousDisk = disk

        let network = SystemProbe.networkCounters()
        if !previousNetwork.isEmpty, interval > 0 {
            var received: UInt64 = 0
            var sent: UInt64 = 0
            for (name, counter) in network {
                guard let previous = previousNetwork[name] else { continue }
                received += UInt64(counter.received &- previous.received)
                sent += UInt64(counter.sent &- previous.sent)
            }
            networkIn = Double(received) / interval
            networkOut = Double(sent) / interval
        }
        previousNetwork = network

        append(&cpuHistory, MetricPoint(date: now, primary: cpuTotal * 100, secondary: cpuSystem * 100))
        append(&memoryHistory, MetricPoint(date: now, primary: Double(memory.used), secondary: Double(memory.compressed)))
        append(&diskHistory, MetricPoint(date: now, primary: diskRead, secondary: diskWrite))
        append(&networkHistory, MetricPoint(date: now, primary: networkIn, secondary: networkOut))
        hasSample = true

        processTick += 1
        if processSubscribers > 0, processTick % 2 == 0 { refreshProcesses() }
    }

    private func append(_ history: inout [MetricPoint], _ point: MetricPoint) {
        history.append(point)
        if history.count > Self.historyLimit { history.removeFirst(history.count - Self.historyLimit) }
    }

    private func refreshProcesses() {
        let probe = processProbe
        processQueue.async { [weak self] in
            let samples = probe.sample()
            Task { @MainActor in self?.processes = samples }
        }
    }
}

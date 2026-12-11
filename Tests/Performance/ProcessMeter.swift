import Darwin
import Foundation

struct ProcessMeter {
    struct Usage {
        let cpuNS: UInt64
        let energyNJ: UInt64
        let rss: UInt64
        let footprint: UInt64
    }

    private(set) var samples = 0
    private(set) var childSamples = 0
    private(set) var peakRSS: UInt64 = 0
    private(set) var peakFootprint: UInt64 = 0
    private(set) var maxIPSockets = 0
    private(set) var socketReadFailures = 0
    private(set) var children: [pid_t: Usage] = [:]
    private(set) var network: NetTop?
    private static let nanosecondsPerTick: Double = {
        var timebase = mach_timebase_info_data_t()
        mach_timebase_info(&timebase)
        return Double(timebase.numer) / Double(timebase.denom)
    }()

    mutating func sample() {
        let pid = getpid()
        guard let own = Self.usage(pid) else { return }
        let workerPIDs = Self.childPIDs(pid).filter { $0 != network?.pid }
        if let worker = workerPIDs.first, network == nil {
            network = NetTop(app: pid, worker: worker)
        }
        var rss = own.rss
        var footprint = own.footprint
        var ipSockets = 0
        var sampledWorker = false
        for child in workerPIDs {
            guard let usage = Self.usage(child) else { continue }
            children[child] = usage
            sampledWorker = true
            rss += usage.rss
            footprint += usage.footprint
        }
        for process in [pid] + workerPIDs {
            if let sockets = Self.ipSockets(process) {
                ipSockets += sockets
            } else {
                socketReadFailures += 1
            }
        }
        samples += 1
        if sampledWorker { childSamples += 1 }
        peakRSS = max(peakRSS, rss)
        peakFootprint = max(peakFootprint, footprint)
        maxIPSockets = max(maxIPSockets, ipSockets)
    }

    static func usage(_ pid: pid_t) -> Usage? {
        var raw = rusage_info_v6()
        let result = withUnsafeMutablePointer(to: &raw) { pointer in
            pointer.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                proc_pid_rusage(pid, RUSAGE_INFO_V6, $0)
            }
        }
        guard result == 0 else { return nil }
        let cpuNS = UInt64(Double(raw.ri_user_time + raw.ri_system_time) * nanosecondsPerTick)
        return Usage(cpuNS: cpuNS, energyNJ: raw.ri_energy_nj,
                     rss: raw.ri_resident_size, footprint: raw.ri_phys_footprint)
    }

    private static func childPIDs(_ parent: pid_t) -> [pid_t] {
        var pids = [pid_t](repeating: 0, count: 32)
        let count = pids.withUnsafeMutableBytes {
            proc_listchildpids(parent, $0.baseAddress, Int32($0.count))
        }
        return Array(pids.prefix(max(0, Int(count)))).filter { $0 > 0 }
    }

    private static func ipSockets(_ pid: pid_t) -> Int? {
        // An FD can close before its socket details are read.
        let recordSize = MemoryLayout<proc_fdinfo>.stride
        let available = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, nil, 0)
        guard available > 0 else { return nil }
        var fds = [proc_fdinfo](repeating: proc_fdinfo(), count: Int(available) / recordSize + 16)
        let bytes = fds.withUnsafeMutableBytes {
            proc_pidinfo(pid, PROC_PIDLISTFDS, 0, $0.baseAddress, Int32($0.count))
        }
        guard bytes > 0 else { return nil }
        var count = 0
        for fd in fds.prefix(Int(bytes) / recordSize) where fd.proc_fdtype == PROX_FDTYPE_SOCKET {
            var socket = socket_fdinfo()
            let read = proc_pidfdinfo(pid, fd.proc_fd, PROC_PIDFDSOCKETINFO,
                                     &socket, Int32(MemoryLayout<socket_fdinfo>.size))
            guard read > 0 else { continue }
            if socket.psi.soi_family == AF_INET || socket.psi.soi_family == AF_INET6 {
                count += 1
            }
        }
        return count
    }
}

final class NetTop {
    private let process = Process()
    private let output = Pipe()
    private let errors = Pipe()
    private var launched = false

    var pid: pid_t? { launched ? process.processIdentifier : nil }

    init(app: pid_t, worker: pid_t) {
        process.executableURL = URL(fileURLWithPath: "/usr/bin/nettop")
        process.arguments = ["-n", "-x", "-P", "-L", "10", "-J", "bytes_in,bytes_out",
                             "-p", String(app), "-p", String(worker)]
        process.standardOutput = output
        process.standardError = errors
        do {
            try process.run()
            launched = true
        } catch {
            print("nettop launch unavailable")
        }
    }

    func report() {
        guard launched else { return }
        if process.isRunning { process.terminate() }
        process.waitUntilExit()
        let stats = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        let error = String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        var rows = 0
        var maxIn: UInt64 = 0
        var maxOut: UInt64 = 0
        for line in stats.split(separator: "\n") {
            let fields = line.split(separator: ",", omittingEmptySubsequences: false)
            guard fields.count >= 3, let received = UInt64(fields[1]), let sent = UInt64(fields[2]) else { continue }
            rows += 1
            maxIn = max(maxIn, received)
            maxOut = max(maxOut, sent)
        }
        if rows > 0 {
            print("nettop process rows: \(rows); maximum cumulative TCP/UDP bytes received: \(maxIn), sent: \(maxOut)")
        } else {
            print("nettop reported no per-process TCP/UDP byte rows")
        }
        if !error.isEmpty { print("nettop diagnostic: \(error)") }
    }
}

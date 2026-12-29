// Console Listener – a Console referencia-lejátszójának segédprogramja (macOS 14.2+)
//
// A böngészők (YouTube) VAGY az Apple Music alkalmazás hangját a macOS saját "process tap" funkciójával
// hallgatja – meghajtó nélkül; más alkalmazást nem érint. Hangnemet / tempót / ütemet is mér. Semmit nem rögzít és nem tölt le: a hangot csak
// méri (ugyanazzal az algoritmussal, mint a Console_RefMeter.jsfx), és A/B-hez visszajátssza.
//   - A megcsapolt alkalmazások hangja a kimeneten némítva van; REF állásban a Listener játssza le
//     (a Console által küldött szintillesztő erősítéssel), MIX állásban csend – így tiszta az A/B.
//   - Vezérlés:  ~/Reaper/Console/listener_ctl.txt   (a Console írja: mode, gain, reset, source, quit)
//   - Mérés:     ~/Reaper/Console/listener_meas.txt  (a Listener írja, 10x / s)
// Fordítás: build_listener.sh (a Console_Install.lua futtatja; Xcode Command Line Tools kell hozzá).

import Foundation
import CoreAudio
import AudioToolbox
import Accelerate

setvbuf(stdout, nil, _IOLBF, 0)
let home = FileManager.default.homeDirectoryForCurrentUser.path
let dir = home + "/Reaper/Console"
try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
let ctlPath = dir + "/listener_ctl.txt"
let measPath = dir + "/listener_meas.txt"

func lg(_ s: String) {
    let line = "\(Date()) \(s)\n"
    if let h = FileHandle(forWritingAtPath: dir + "/listener_log.txt") {
        h.seekToEndOfFile(); h.write(line.data(using: .utf8)!); h.closeFile()
    } else {
        try? line.write(toFile: dir + "/listener_log.txt", atomically: true, encoding: .utf8)
    }
}

// ------------------------------------------------------------------ Core Audio segédek
func getProp<T>(_ obj: AudioObjectID, _ sel: AudioObjectPropertySelector, _ def: T,
                scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> T {
    var addr = AudioObjectPropertyAddress(mSelector: sel, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    var v = def
    var size = UInt32(MemoryLayout<T>.size)
    let st = AudioObjectGetPropertyData(obj, &addr, 0, nil, &size, &v)
    return st == noErr ? v : def
}
func getString(_ obj: AudioObjectID, _ sel: AudioObjectPropertySelector) -> String? {
    var addr = AudioObjectPropertyAddress(mSelector: sel, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    var cf: Unmanaged<CFString>? = nil
    var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
    let st = AudioObjectGetPropertyData(obj, &addr, 0, nil, &size, &cf)
    guard st == noErr, let s = cf?.takeRetainedValue() else { return nil }
    return s as String
}
func processObjects() -> [AudioObjectID] {
    var addr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyProcessObjectList,
                                          mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    var size: UInt32 = 0
    guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size) == noErr else { return [] }
    var list = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
    guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &list) == noErr else { return [] }
    return list
}

// ------------------------------------------------------------------ mérő (a Console_RefMeter.jsfx megfelelője)
final class Meter {
    let sr: Double
    let NB = 31, FN = 8192
    // K-súlyozás
    var pb0 = 0.0, pb1 = 0.0, pb2 = 0.0, pa1 = 0.0, pa2 = 0.0, ha1 = 0.0, ha2 = 0.0
    var pl1 = 0.0, pl2 = 0.0, hl1 = 0.0, hl2 = 0.0, pr1 = 0.0, pr2 = 0.0, hr1 = 0.0, hr2 = 0.0
    // true peak
    var tpc = [Double](repeating: 0, count: 48)
    var xl = [Double](repeating: 0, count: 12), xr = [Double](repeating: 0, count: 12)
    var tpMax = 0.0, tpLive = 0.0, spMax = 0.0, tpDec = 0.0
    // blokkok
    var subN = 4800, subPos = 0, acc = 0.0, nsub = 0
    var subE = [Double](repeating: 0, count: 30)
    var hcnt = [Double](repeating: 0, count: 900), hE = [Double](repeating: 0, count: 900)
    var I = -100.0, Mlu = -100.0, Slu = -100.0, Smax = -100.0, measT = 0.0
    // fázis / szélesség
    var tauA = 0.0, aLR = 0.0, aLL = 0.0, aRR = 0.0, aMM = 0.0, aSS = 0.0
    var bLR = 0.0, bLL = 0.0, bRR = 0.0, bMM = 0.0, bSS = 0.0
    var cLR = 0.0, cLL = 0.0, cRR = 0.0, cMM = 0.0, cSS = 0.0
    // sávonkénti szélesség
    var lb = [0.0, 0.0, 0.0], la = [0.0, 0.0], hb = [0.0, 0.0, 0.0], ha = [0.0, 0.0]
    var st = [Double](repeating: 0, count: 8)   // lm1 lm2 ls1 ls2 hm1 hm2 hs1 hs2
    var z = [Double](repeating: 0, count: 6), r = [Double](repeating: 0, count: 6), q = [Double](repeating: 0, count: 6)
    // spektrum
    var ring = [Float](repeating: 0, count: 8192), rpos = 0, hop = 0
    var win = [Float](repeating: 0, count: 8192)
    var binband = [Int](repeating: -1, count: 4096)
    var blive = [Double](repeating: 0, count: 31), bsum = [Double](repeating: 0, count: 31), nframes = 0.0
    var bmed = [Double](repeating: 0, count: 31), medA = 0.0
    var fftSetup: FFTSetup
    var re = [Float](repeating: 0, count: 4096), im = [Float](repeating: 0, count: 4096)
    var frame = [Float](repeating: 0, count: 8192)
    // hangnem / tempó / ütem (a Console_KeyTempo.jsfx megfelelője)
    let HOPF = 512, NL = 321
    var pcmap = [Int](repeating: -1, count: 4096)
    var kChroma = [Double](repeating: 0, count: 12), kNfr = 0.0
    var kAcf = [Double](repeating: 0, count: 321), kAcfl = [Double](repeating: 0, count: 321)
    var kEnvr = [Double](repeating: 0, count: 1024), kEnvl = [Double](repeating: 0, count: 1024), kEpos = 0
    var kClo = 0.0, kChi = 0.0, kLo = 0.0, kHp = 0.0, kElo = 0.0, kEmid = 0.0, kEhi = 0.0
    var kPlo = 0.0, kPmid = 0.0, kPhi = 0.0, kEmean = 0.0, kLmean = 0.0, kPtot = 0.0, kFpos = 0, kMeas = 0.0

    init(sr: Double) {
        self.sr = sr
        fftSetup = vDSP_create_fftsetup(13, FFTRadix(kFFTRadix2))!
        var f0 = 1681.974450955533, Q = 0.7071752369554196
        var K = tan(Double.pi * f0 / sr)
        let Vh = pow(10, 3.999843853973347 / 20), Vb = pow(Vh, 0.4996667741545416)
        var a0 = 1 + K / Q + K * K
        pb0 = (Vh + Vb * K / Q + K * K) / a0; pb1 = 2 * (K * K - Vh) / a0; pb2 = (Vh - Vb * K / Q + K * K) / a0
        pa1 = 2 * (K * K - 1) / a0; pa2 = (1 - K / Q + K * K) / a0
        f0 = 38.13547087602444; Q = 0.5003270373238773
        K = tan(Double.pi * f0 / sr); a0 = 1 + K / Q + K * K
        ha1 = 2 * (K * K - 1) / a0; ha2 = (1 - K / Q + K * K) / a0
        for i in 0..<48 {
            let t = (Double(i) - 23.5) / 4
            let w = 0.42 - 0.5 * cos(2 * Double.pi * (Double(i) + 0.5) / 48) + 0.08 * cos(4 * Double.pi * (Double(i) + 0.5) / 48)
            tpc[i] = (abs(t) < 1e-6 ? 1 : sin(Double.pi * t) / (Double.pi * t)) * w
        }
        for i in 0..<FN { win[i] = Float(0.5 - 0.5 * cos(2 * Double.pi * Double(i) / Double(FN))) }
        for b in 0..<NB {
            let fc = 1000 * pow(2, Double(b - 17) / 3)
            let lo = fc * pow(2, -1.0 / 6), hi = fc * pow(2, 1.0 / 6)
            for i in 1..<(FN / 2) {
                let f = Double(i) * sr / Double(FN)
                if f >= lo && f < hi { binband[i] = b }
            }
        }
        for i in 0..<(FN / 2) {
            let f = Double(i) * sr / Double(FN)
            if f >= 65 && f <= 2100 {
                let n = Int(floor(12 * log2(f / 440) + 69 + 0.5))
                pcmap[i] = ((n % 12) + 12) % 12
            }
        }
        kClo = exp(-2 * Double.pi * 150 / sr); kChi = exp(-2 * Double.pi * 2000 / sr)
        subN = Int(sr * 0.1)
        medA = exp(-1 / (8 * sr / Double(FN / 2)))
        tauA = exp(-1 / (sr * 0.3))
        tpDec = exp(-1 / (sr * 3))
        K = tan(Double.pi * 150 / sr); a0 = 1 + K * 1.41421356 + K * K
        lb = [K * K / a0, 2 * K * K / a0, K * K / a0]; la = [2 * (K * K - 1) / a0, (1 - K * 1.41421356 + K * K) / a0]
        K = tan(Double.pi * 2000 / sr); a0 = 1 + K * 1.41421356 + K * K
        hb = [1 / a0, -2 / a0, 1 / a0]; ha = [2 * (K * K - 1) / a0, (1 - K * 1.41421356 + K * K) / a0]
    }
    func reset() {
        hcnt = [Double](repeating: 0, count: 900); hE = [Double](repeating: 0, count: 900)
        subE = [Double](repeating: 0, count: 30); bsum = [Double](repeating: 0, count: 31); bmed = [Double](repeating: 0, count: 31)
        nframes = 0; tpMax = 0; spMax = 0; Smax = -100; I = -100; Mlu = -100; Slu = -100; measT = 0
        nsub = 0; subPos = 0; acc = 0; cLR = 0; cLL = 0; cRR = 0; cMM = 0; cSS = 0
        r = [Double](repeating: 0, count: 6); q = [Double](repeating: 0, count: 6)
        kChroma = [Double](repeating: 0, count: 12); kNfr = 0
        kAcf = [Double](repeating: 0, count: NL); kAcfl = [Double](repeating: 0, count: NL)
        kEnvr = [Double](repeating: 0, count: 1024); kEnvl = [Double](repeating: 0, count: 1024)
        kEmean = 0; kLmean = 0; kPtot = 0; kMeas = 0; kElo = 0; kEmid = 0; kEhi = 0; kPlo = 0; kPmid = 0; kPhi = 0; kEpos = 0
    }
    // onset-erősség keretenként (512 minta) + inkrementális autokorreláció
    @inline(__always) func ktSample(_ m: Double) {
        kLo = kLo * kClo + m * (1 - kClo)
        kHp = kHp * kChi + m * (1 - kChi); let hi = m - kHp
        let mi = m - kLo - hi
        kElo += kLo * kLo; kEmid += mi * mi; kEhi += hi * hi
        kFpos += 1
        if kFpos < HOPF { return }
        kFpos = 0
        let H = Double(HOPF)
        let tot = (kElo + kEmid + kEhi) / H
        let l1 = log(kElo / H + 1e-10), l2 = log(kEmid / H + 1e-10), l3 = log(kEhi / H + 1e-10)
        let fl = tot > 1e-6 ? max(0, l1 - kPlo) + max(0, l2 - kPmid) + max(0, l3 - kPhi) : 0
        kPlo = l1; kPmid = l2; kPhi = l3
        kElo = 0; kEmid = 0; kEhi = 0
        kEmean = 0.995 * kEmean + 0.005 * fl
        let x = fl - kEmean
        kEnvr[kEpos] = x
        let lf = max(0, tot - kPtot); kPtot = tot
        kLmean = 0.995 * kLmean + 0.005 * lf
        let xl = lf - kLmean
        kEnvl[kEpos] = xl
        if tot > 1e-6 {
            for L in 0..<NL {
                let j = (kEpos - L + 1024) % 1024
                kAcf[L] += x * kEnvr[j]; kAcfl[L] += xl * kEnvl[j]
            }
            kMeas += H / sr
        }
        kEpos = (kEpos + 1) % 1024
    }
    @inline(__always) func bq(_ x: Double, _ b: [Double], _ a: [Double], _ i: Int) -> Double {
        let y = b[0] * x + st[i]
        st[i] = b[1] * x - a[0] * y + st[i + 1]
        st[i + 1] = b[2] * x - a[1] * y
        return y
    }
    func process(_ l: Double, _ rr: Double) {
        spMax = max(spMax, max(abs(l), abs(rr)))
        for k in stride(from: 11, to: 0, by: -1) { xl[k] = xl[k - 1]; xr[k] = xr[k - 1] }
        xl[0] = l; xr[0] = rr
        for ph in 0..<4 {
            var yl = 0.0, yr = 0.0
            for k in 0..<12 { let c = tpc[ph + 4 * k]; yl += c * xl[k]; yr += c * xr[k] }
            let p = max(abs(yl), abs(yr))
            tpMax = max(tpMax, p); tpLive = max(tpLive, p)
        }
        tpLive *= tpDec
        let kl1 = pb0 * l + pl1; pl1 = pb1 * l - pa1 * kl1 + pl2; pl2 = pb2 * l - pa2 * kl1
        let kl = kl1 + hl1; hl1 = -2 * kl1 - ha1 * kl + hl2; hl2 = kl1 - ha2 * kl
        let kr1 = pb0 * rr + pr1; pr1 = pb1 * rr - pa1 * kr1 + pr2; pr2 = pb2 * rr - pa2 * kr1
        let kr = kr1 + hr1; hr1 = -2 * kr1 - ha1 * kr + hr2; hr2 = kr1 - ha2 * kr
        acc += kl * kl + kr * kr
        let m = 0.5 * (l + rr), s = 0.5 * (l - rr)
        aLR = tauA * aLR + l * rr; aLL = tauA * aLL + l * l; aRR = tauA * aRR + rr * rr
        aMM = tauA * aMM + m * m; aSS = tauA * aSS + s * s
        bLR += l * rr; bLL += l * l; bRR += rr * rr; bMM += m * m; bSS += s * s
        let mlo = bq(m, lb, la, 0), slo = bq(s, lb, la, 2), mhi = bq(m, hb, ha, 4), shi = bq(s, hb, ha, 6)
        let mmi = m - mlo - mhi, smi = s - slo - shi
        z[0] += mlo * mlo; z[1] += mmi * mmi; z[2] += mhi * mhi; z[3] += slo * slo; z[4] += smi * smi; z[5] += shi * shi
        ktSample(m)
        ring[rpos] = Float(m); rpos = (rpos + 1) % FN
        hop += 1
        if hop >= FN / 2 { hop = 0; spectrum() }
        subPos += 1
        if subPos >= subN { block() }
    }
    func spectrum() {
        for i in 0..<FN { frame[i] = ring[(rpos + i) % FN] * win[i] }
        re.withUnsafeMutableBufferPointer { rp in
            im.withUnsafeMutableBufferPointer { ip in
                var sc = DSPSplitComplex(realp: rp.baseAddress!, imagp: ip.baseAddress!)
                frame.withUnsafeBufferPointer { fp in
                    fp.baseAddress!.withMemoryRebound(to: DSPComplex.self, capacity: FN / 2) { cp in
                        vDSP_ctoz(cp, 2, &sc, 1, vDSP_Length(FN / 2))
                    }
                }
                vDSP_fft_zrip(fftSetup, &sc, 1, 13, FFTDirection(FFT_FORWARD))
            }
        }
        // kroma (keretenként normált, csak hallható jelnél); a zrip 2x skálája miatt a küszöb 1.0
        var fsum = 0.0
        var mag = [Double](repeating: 0, count: FN / 2)
        for i in 1..<(FN / 2) where pcmap[i] >= 0 {
            mag[i] = Double(sqrt(re[i] * re[i] + im[i] * im[i])); fsum += mag[i]
        }
        if fsum > 1.0 {
            for i in 1..<(FN / 2) where pcmap[i] >= 0 { kChroma[pcmap[i]] += mag[i] / fsum }
            kNfr += 1
        }
        var bp = [Double](repeating: 0, count: NB)
        for i in 1..<(FN / 2) {
            let b = binband[i]
            if b >= 0 { bp[b] += Double(re[i] * re[i] + im[i] * im[i]) / 4 }   // zrip: 2x skála
        }
        for b in 0..<NB {
            blive[b] = 0.7 * blive[b] + 0.3 * bp[b]
            if Mlu > -50 { bsum[b] += bp[b]; bmed[b] = medA * bmed[b] + (1 - medA) * bp[b] }
        }
        if Mlu > -50 { nframes += 1 }
    }
    func block() {
        subE[nsub % 30] = acc / Double(subN); nsub += 1; acc = 0; subPos = 0
        var e4 = 0.0, e30 = 0.0
        let n4 = min(4, nsub), n30 = min(30, nsub)
        for j in 0..<n4 { e4 += subE[(nsub - 1 - j) % 30] }
        for j in 0..<n30 { e30 += subE[(nsub - 1 - j) % 30] }
        e4 /= Double(max(1, n4)); e30 /= Double(max(1, n30))
        Mlu = -0.691 + 10 * log10(e4 + 1e-10)
        Slu = -0.691 + 10 * log10(e30 + 1e-10)
        if nsub >= 30 { Smax = max(Smax, Slu) }
        if nsub >= 4 && Mlu > -70 {
            let hb = min(899, max(0, Int((Mlu + 70) * 10)))
            hcnt[hb] += 1; hE[hb] += e4; measT += 0.1
            var te = 0.0, tc = 0.0
            for j in 0..<900 { te += hE[j]; tc += hcnt[j] }
            let rel = -0.691 + 10 * log10(te / max(1, tc)) - 10
            let j0 = max(0, Int((rel + 70) * 10))
            te = 0; tc = 0
            if j0 < 900 { for j in j0..<900 { te += hE[j]; tc += hcnt[j] } }
            I = tc > 0 ? -0.691 + 10 * log10(te / tc) : -100
            cLR += bLR; cLL += bLL; cRR += bRR; cMM += bMM; cSS += bSS
            for k in 0..<6 { r[k] += z[k]; q[k] = 0.9876 * q[k] + z[k] }
        }
        bLR = 0; bLL = 0; bRR = 0; bMM = 0; bSS = 0
        z = [Double](repeating: 0, count: 6)
    }
    func db(_ x: Double) -> Double { 20 * log10(x + 1e-10) }
    func report() -> String {
        func w(_ s: Double, _ m: Double) -> Double { 100 * sqrt(s / (m + 1e-12)) }
        var o = "alive \(Date().timeIntervalSince1970)\n"
        o += String(format: "M %.3f\nS %.3f\nI %.3f\nsecs %.2f\nTP %.3f\nSP %.3f\nSmax %.3f\nTPlive %.3f\n",
                    Mlu, Slu, I, measT, db(tpMax), db(spMax), Smax, db(tpLive))
        o += String(format: "corrlive %.4f\ncorr %.4f\nwidthlive %.2f\nwidth %.2f\n",
                    aLR / sqrt(aLL * aRR + 1e-12), cLR / sqrt(cLL * cRR + 1e-12), w(aSS, aMM), w(cSS, cMM))
        o += String(format: "wl %.2f\nwm %.2f\nwh %.2f\n", w(r[3], r[0]), w(r[4], r[1]), w(r[5], r[2]))
        o += String(format: "wlm %.2f\nwmm %.2f\nwhm %.2f\n", w(q[3], q[0]), w(q[4], q[1]), w(q[5], q[2]))
        let N2 = Double(FN * FN)
        o += "speclive " + blive.map { String(format: "%.2f", 10 * log10($0 / N2 + 1e-10) + 6) }.joined(separator: " ") + "\n"
        o += "specmed " + bmed.map { String(format: "%.2f", 10 * log10($0 / N2 + 1e-10) + 6) }.joined(separator: " ") + "\n"
        o += "spec " + bsum.map { String(format: "%.2f", nframes > 0 ? 10 * log10($0 / nframes / N2 + 1e-10) + 6 : -100) }.joined(separator: " ") + "\n"
        o += String(format: "ktfps %.4f\nktsecs %.2f\n", sr / Double(HOPF), kMeas)
        o += "ktchroma " + kChroma.map { String(format: "%.6g", kNfr > 0 ? $0 / kNfr : 0) }.joined(separator: " ") + "\n"
        o += "ktacf " + kAcf.map { String(format: "%.6g", $0) }.joined(separator: " ") + "\n"
        o += "ktacfl " + kAcfl.map { String(format: "%.6g", $0) }.joined(separator: " ") + "\n"
        return o
    }
}

// ------------------------------------------------------------------ vezérlés
// Két független egység: A = a referencia (forrás: source), B = a második referencia (forrás: sourceb).
// Forrás: "browser" (YouTube és társai), "music" (Apple Music) vagy "none". Mindkét egység némítja a saját
// alkalmazását (mutedWhenTapped), és csak akkor játssza vissza, ha a Console azt kéri (mode ref / refb).
var mode = "mix"          // "mix" = csend, "ref" = A szól, "refb" = B szól
var quit = false
var lastReset = -1, lastResetB = -1

// Csak a böngészők hangja (a hangot gyakran külön segédfolyamat adja: Chrome Helper, WebKit GPU …),
// illetve csak az Apple Music. Minden más alkalmazás (QuickTime, FaceTime, Zoom, rendszerhangok) érintetlen.
let browserIDs = ["com.apple.safari", "com.apple.webkit", "com.google.chrome", "org.chromium", "org.mozilla.firefox",
                  "com.microsoft.edgemac", "company.thebrowser", "com.brave.browser", "com.operasoftware", "com.vivaldi",
                  "app.zen-browser", "com.duckduckgo"]
let musicIDs = ["com.apple.music"]
func processesFor(_ src: String) -> [AudioObjectID] {
    if src != "browser" && src != "music" { return [] }
    var list: [AudioObjectID] = []
    let me = getpid()
    let ids = src == "music" ? musicIDs : browserIDs
    for p in processObjects() {
        let pid: pid_t = getProp(p, kAudioProcessPropertyPID, pid_t(0))
        let bid = (getString(p, kAudioProcessPropertyBundleID) ?? "").lowercased()
        if pid == me || bid.contains("cockos") || bid.contains("reaper") { continue }
        if ids.contains(where: { bid.hasPrefix($0) }) { list.append(p) }
    }
    return list.sorted()
}

let outDev: AudioObjectID = getProp(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultOutputDevice, AudioObjectID(0))
let outUID: String = getString(outDev, kAudioDevicePropertyDeviceUID) ?? ""
if outUID.isEmpty { lg("no default output device"); exit(1) }
let NOOBJ = AudioObjectID(kAudioObjectUnknown)

final class Unit {
    let name: String, playMode: String, path: String
    var source = "none"
    var gainLin: Float = 1
    var meter: Meter? = nil
    let lock = NSLock()
    var tapID = AudioObjectID(kAudioObjectUnknown)
    var aggID = AudioObjectID(kAudioObjectUnknown)
    var procID: AudioDeviceIOProcID? = nil
    var tapped: [AudioObjectID] = []
    var running = false
    let queue: DispatchQueue
    init(_ name: String, _ playMode: String, _ path: String) {
        self.name = name; self.playMode = playMode; self.path = path
        queue = DispatchQueue(label: "console.listener.io." + name, qos: .userInteractive)
    }
    func stop() {
        if aggID != NOOBJ {
            AudioDeviceStop(aggID, procID)
            if let p = procID { AudioDeviceDestroyIOProcID(aggID, p) }
            AudioHardwareDestroyAggregateDevice(aggID)
        }
        if tapID != NOOBJ { AudioHardwareDestroyProcessTap(tapID) }
        procID = nil; aggID = AudioObjectID(kAudioObjectUnknown); tapID = AudioObjectID(kAudioObjectUnknown)
        running = false; tapped = []
    }
    func start(_ procs: [AudioObjectID]) -> Bool {
        let tapDesc = CATapDescription(stereoMixdownOfProcesses: procs)
        tapDesc.uuid = UUID()
        tapDesc.muteBehavior = .mutedWhenTapped   // az alkalmazás csak a Listeneren át szól (A/B)
        var err = AudioHardwareCreateProcessTap(tapDesc, &tapID)
        if err != noErr { lg("[\(name)] AudioHardwareCreateProcessTap failed: \(err) (System Audio Recording permission?)"); tapID = AudioObjectID(kAudioObjectUnknown); return false }
        let aggDesc: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Console Listener " + name,
            kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceMainSubDeviceKey: outUID,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: outUID]],
            kAudioAggregateDeviceTapListKey: [[kAudioSubTapDriftCompensationKey: true, kAudioSubTapUIDKey: tapDesc.uuid.uuidString]],
        ]
        err = AudioHardwareCreateAggregateDevice(aggDesc as CFDictionary, &aggID)
        if err != noErr { lg("[\(name)] AudioHardwareCreateAggregateDevice failed: \(err)"); stop(); return false }
        if meter == nil {
            let sr: Double = getProp(aggID, kAudioDevicePropertyNominalSampleRate, Float64(48000))
            meter = Meter(sr: sr)
            lg("[\(name)] meter sample rate \(sr), output \(outUID)")
        }
        err = AudioDeviceCreateIOProcIDWithBlock(&procID, aggID, queue) { [unowned self] _, inData, _, outData, _ in
            let ins = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: inData))
            let outs = UnsafeMutableAudioBufferListPointer(outData)
            // a tap a bemeneti lista végén: vagy egy 2 csatornás interleaved puffer, vagy két mono puffer
            var L: UnsafeMutablePointer<Float>? = nil, R: UnsafeMutablePointer<Float>? = nil
            var stride = 1, frames = 0
            if ins.count >= 1, let last = ins.last, last.mNumberChannels == 2, let d = last.mData {
                L = d.assumingMemoryBound(to: Float.self); R = L! + 1; stride = 2
                frames = Int(last.mDataByteSize) / (MemoryLayout<Float>.size * 2)
            } else if ins.count >= 2, let d0 = ins[ins.count - 2].mData, let d1 = ins[ins.count - 1].mData {
                L = d0.assumingMemoryBound(to: Float.self); R = d1.assumingMemoryBound(to: Float.self)
                frames = Int(ins[ins.count - 1].mDataByteSize) / MemoryLayout<Float>.size
            }
            if let l = L, let r = R, self.lock.try() {
                if let m = self.meter { for i in 0..<frames { m.process(Double(l[i * stride]), Double(r[i * stride])) } }
                self.lock.unlock()
            }
            let g: Float = (mode == self.playMode) ? self.gainLin : 0
            var ch = 0
            for b in outs {
                guard let d = b.mData else { continue }
                let p = d.assumingMemoryBound(to: Float.self)
                let n = Int(b.mNumberChannels)
                let fr = Int(b.mDataByteSize) / (MemoryLayout<Float>.size * max(1, n))
                for i in 0..<fr {
                    for c in 0..<n {
                        let src = ((ch + c) % 2 == 0) ? L : R
                        p[i * n + c] = (src != nil && i < frames) ? src![i * stride] * g : 0
                    }
                }
                ch += n
            }
        }
        if err != noErr { lg("[\(name)] IOProc failed: \(err)"); stop(); return false }
        err = AudioDeviceStart(aggID, procID)
        if err != noErr { lg("[\(name)] AudioDeviceStart failed: \(err)"); stop(); return false }
        tapped = procs; running = true
        lg("[\(name)] tapping \(procs.count) \(source == "music" ? "Apple Music" : "browser") audio process(es)")
        return true
    }
    // forrás-változás vagy új hangfolyamat: a tap újraépítése
    func refresh() {
        let now = processesFor(source)
        if now == tapped { return }
        if running { stop() }
        if !now.isEmpty { _ = start(now) }
    }
    func reset() { lock.lock(); meter?.reset(); lock.unlock() }
    func write() {
        lock.lock()
        var rep = meter?.report() ?? "alive \(Date().timeIntervalSince1970)\n"
        lock.unlock()
        if source == "none" { rep = "alive \(Date().timeIntervalSince1970)\noff 1\n" }
        else if !running { rep += "waiting 1\n" }
        rep += "source \(source)\n"
        try? rep.write(toFile: path, atomically: true, encoding: .utf8)
    }
}
let unitA = Unit("A", "ref", measPath)
let unitB = Unit("B", "refb", dir + "/listener_meas_b.txt")
let units = [unitA, unitB]

func readCtl() {
    guard let s = try? String(contentsOfFile: ctlPath, encoding: .utf8) else { return }
    for line in s.split(separator: "\n") {
        let p = line.split(separator: " ")
        guard p.count >= 2 else { continue }
        let v = String(p[1])
        switch p[0] {
        case "mode": mode = v
        case "gain": if let g = Double(v) { unitA.gainLin = Float(pow(10, max(-60, min(24, g)) / 20)) }
        case "gainb": if let g = Double(v) { unitB.gainLin = Float(pow(10, max(-60, min(24, g)) / 20)) }
        case "reset": if let r = Int(v) { if lastReset >= 0 && r != lastReset { unitA.reset() }; lastReset = r }
        case "resetb": if let r = Int(v) { if lastResetB >= 0 && r != lastResetB { unitB.reset() }; lastResetB = r }
        case "source": unitA.source = (v == "music" || v == "browser") ? v : "none"
        case "sourceb": unitB.source = (v == "music" || v == "browser") ? v : "none"
        case "quit": if v == "1" { quit = true }
        default: break
        }
    }
    // ugyanazt a forrást nem hallgathatja két egység
    if unitB.source == unitA.source { unitB.source = "none" }
}

func shutdown() {
    for u in units { u.stop() }
    try? "alive 0\nstopped 1\n".write(toFile: measPath, atomically: true, encoding: .utf8)
    try? "alive 0\nstopped 1\n".write(toFile: unitB.path, atomically: true, encoding: .utf8)
    lg("stopped")
    exit(0)
}
signal(SIGTERM) { _ in quit = true }
signal(SIGINT) { _ in quit = true }
readCtl()
lg("started (A: \(unitA.source), B: \(unitB.source))")

// REAPER fut-e még (pgrep); ha nem, a Listener azonnal kilép és a megcsapolt alkalmazás újra szól.
func reaperRunning() -> Bool {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/pgrep")
    p.arguments = ["-xi", "reaper"]
    p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
    do { try p.run() } catch { return true }
    p.waitUntilExit()
    return p.terminationStatus == 0
}
var reaperMissing = 0

// 10x / s: vezérlés + mérés kiírása; 5x / s: tap frissítése (gyorsan, hogy a megcsapolt alkalmazás hangja ne
// szivárogjon ki). Kilépés: a Console kérésére, ha a REAPER leállt, vagy ha a Console 5 percig nem jelentkezik.
var tick = 0
let t = Timer(timeInterval: 0.1, repeats: true) { _ in
    readCtl()
    if quit { shutdown() }
    tick += 1
    if tick % 20 == 5 {
        if reaperRunning() { reaperMissing = 0 } else { reaperMissing += 1 }
        if reaperMissing >= 2 { lg("REAPER is not running"); shutdown() }
    }
    if tick % 2 == 1 { for u in units { u.refresh() } }
    for u in units { u.write() }
    if let a = try? FileManager.default.attributesOfItem(atPath: ctlPath), let d = a[.modificationDate] as? Date,
       Date().timeIntervalSince(d) > 300 { lg("Console went away"); shutdown() }
}
RunLoop.main.add(t, forMode: .common)
RunLoop.main.run()

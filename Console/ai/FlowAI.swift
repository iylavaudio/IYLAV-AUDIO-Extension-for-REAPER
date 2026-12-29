// FlowAI.swift – IYLAV AUDIO – Extension for REAPER: offline AI tools for the Console (macOS, Apple Silicon / Intel).
//   flow_ai midi  <audio> <out.txt> [start_s] [length_s] [onset] [frame] [min_ms] [min_hz] [max_hz]
//       Audio → MIDI with Spotify Basic Pitch (Apache-2.0, CoreML model ai/models/BasicPitch.mlpackage).
//       Post-processing is a line-by-line port of basic_pitch/note_creation.py.
//       Output lines:  N <start_s> <end_s> <pitch> <velocity>   and   B <time_s> <bend -8192..8191>  (bends after their note)
//   flow_ai stems <audio> <out_dir> [start_s] [length_s]
//       6-stem separation with HTDemucs 6s (Meta, MIT) – see StemSeparator below.
//   flow_ai classify <audio> [start_s] [length_s]
//       What instrument / sound is in the audio: YAMNet (Google, Apache-2.0; Core ML model ai/models/YAMNet.mlpackage,
//       mel matrix ai/models/YAMNet_mel.bin). Output: "F <rms_db> <centroid_hz> <low_ratio> <high_ratio> <patches>" and
//       "C <class_index> <mean_score> <max_score>" lines for the 30 best classes (mean over the non-silent 0.96 s patches).
// Progress: "P <0..100>" lines on stdout; errors: "E <message>" and exit code 1.
//
// Licence notes:
//   Portions of this file (the Basic Pitch note creation: note_creation.py) are ported from
//   https://github.com/spotify/basic-pitch – Copyright 2022 Spotify AB, Apache License 2.0
//   (ai/models/BasicPitch_LICENSE.txt; NOTICE in THIRD_PARTY_NOTICES.txt). Modified for IYLAV (2026):
//   translated from Python to Swift, adapted to Core ML input / output.
//   Portions (STFT / iSTFT, segment blending from demucs htdemucs.py, spec.py, apply.py) are ported from
//   https://github.com/facebookresearch/demucs – Copyright (c) Meta Platforms, Inc. and affiliates, MIT License.
//   The YAMNet front end (classifyCommand: log-mel spectrogram, 0.96 s patches) follows the YAMNet reference
//   (https://github.com/tensorflow/models/tree/master/research/audioset/yamnet – Copyright Google, Apache License 2.0):
//   re-implemented in Swift for IYLAV (2026); the mel matrix is taken from the published YAMNet model.
//   Everything else in this file: IYLAV AUDIO – Extension for REAPER, under its End User Licence (LICENSE.txt).
import Foundation
import AVFoundation
import CoreML
import Accelerate

setvbuf(stdout, nil, _IOLBF, 0)
func fail(_ m: String) -> Never { print("E \(m)"); exit(1) }
func progress(_ p: Double) { print("P \(Int(max(0, min(100, p))))") }

let exeDir = URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath().deletingLastPathComponent()
func modelURL(_ name: String) -> URL {
  // ai/bin/flow_ai → ai/models/<name>
  return exeDir.deletingLastPathComponent().appendingPathComponent("models").appendingPathComponent(name)
}
// a lefordított modell gyorsítótára: ~/Reaper/Console/ai_cache/<name>.mlmodelc
func loadModel(_ name: String, units: MLComputeUnits) -> MLModel {
  let src = modelURL(name)
  guard FileManager.default.fileExists(atPath: src.path) else { fail("model missing: \(src.path)") }
  let cacheDir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Reaper/Console/ai_cache")
  try? FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)
  let compiled = cacheDir.appendingPathComponent((name as NSString).deletingPathExtension + ".mlmodelc")
  let stamp = cacheDir.appendingPathComponent((name as NSString).deletingPathExtension + ".stamp")
  let srcDate = ((try? FileManager.default.attributesOfItem(atPath: src.appendingPathComponent("Manifest.json").path))?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
  let have = (try? String(contentsOf: stamp, encoding: .utf8)) ?? ""
  if !FileManager.default.fileExists(atPath: compiled.path) || have != String(srcDate) {
    do {
      let tmp = try MLModel.compileModel(at: src)
      try? FileManager.default.removeItem(at: compiled)
      try FileManager.default.moveItem(at: tmp, to: compiled)
      try? String(srcDate).write(to: stamp, atomically: true, encoding: .utf8)
    } catch { fail("model compile: \(error.localizedDescription)") }
  }
  let cfg = MLModelConfiguration(); cfg.computeUnits = units
  do { return try MLModel(contentsOf: compiled, configuration: cfg) } catch { fail("model load: \(error.localizedDescription)") }
}

// ---------------------------------------------------------------- hang beolvasása (bármilyen formátum → float, adott frekvencián)
func readAudio(_ path: String, start: Double, length: Double, rate: Double, channels: Int) -> [[Float]] {
  let url = URL(fileURLWithPath: path)
  guard let file = try? AVAudioFile(forReading: url) else { fail("cannot open audio: \(path)") }
  let inFmt = file.processingFormat
  let sr = inFmt.sampleRate
  let startFrame = AVAudioFramePosition(max(0, start) * sr)
  let total = file.length
  var nFrames = total - startFrame
  if length > 0 { nFrames = min(nFrames, AVAudioFramePosition(length * sr)) }
  if nFrames <= 0 { fail("empty audio range") }
  file.framePosition = startFrame
  guard let outFmt = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: rate, channels: AVAudioChannelCount(channels), interleaved: false),
        let conv = AVAudioConverter(from: inFmt, to: outFmt) else { fail("audio converter") }
  conv.sampleRateConverterQuality = AVAudioQuality.max.rawValue
  if inFmt.channelCount == 1 && channels == 2 { conv.channelMap = [0, 0] }
  if inFmt.channelCount > 1 && channels == 1 { conv.downmix = true }
  var out = Array(repeating: [Float](), count: channels)
  let chunk: AVAudioFrameCount = 32768
  var left = nFrames
  var done = false
  while !done {
    let outBuf = AVAudioPCMBuffer(pcmFormat: outFmt, frameCapacity: AVAudioFrameCount(Double(chunk) * rate / sr) + 1024)!
    var err: NSError?
    let st = conv.convert(to: outBuf, error: &err) { _, status in
      if left <= 0 { status.pointee = .endOfStream; return nil }
      let n = AVAudioFrameCount(min(AVAudioFramePosition(chunk), left))
      let b = AVAudioPCMBuffer(pcmFormat: inFmt, frameCapacity: n)!
      do { try file.read(into: b, frameCount: n) } catch { status.pointee = .endOfStream; return nil }
      if b.frameLength == 0 { status.pointee = .endOfStream; return nil }
      left -= AVAudioFramePosition(b.frameLength)
      status.pointee = .haveData
      return b
    }
    if st == .error { fail("audio convert: \(err?.localizedDescription ?? "?")") }
    let n = Int(outBuf.frameLength)
    for c in 0..<channels { out[c].append(contentsOf: UnsafeBufferPointer(start: outBuf.floatChannelData![c], count: n)) }
    if st == .endOfStream || (n == 0 && left <= 0) { done = true }
  }
  return out
}

// ======================================================================= AUDIO → MIDI (Basic Pitch)
enum BP {
  static let sr = 22050.0, hop = 256, fps = 86, annotFrames = 172
  static let nSamples = 22050 * 2 - 256        // 43844
  static let overlapFrames = 30
  static let midiOffset = 21, maxFreqIdx = 87, energyTol = 11
  static let magic = 0.0018
}

func midiCommand(_ a: [String]) {
  guard a.count >= 4 else { fail("usage: flow_ai midi <audio> <out> [start] [len] [onset] [frame] [min_ms] [min_hz] [max_hz]") }
  let path = a[2], outPath = a[3]
  let start = a.count > 4 ? Double(a[4]) ?? 0 : 0
  let len = a.count > 5 ? Double(a[5]) ?? 0 : 0
  let onsetT = Float(a.count > 6 ? Double(a[6]) ?? 0.5 : 0.5)
  let frameT = Float(a.count > 7 ? Double(a[7]) ?? 0.3 : 0.3)
  let minMs = a.count > 8 ? Double(a[8]) ?? 127.7 : 127.7
  let minHz = a.count > 9 ? Double(a[9]) ?? 0 : 0
  let maxHz = a.count > 10 ? Double(a[10]) ?? 0 : 0
  progress(1)
  let audio = readAudio(path, start: start, length: len, rate: BP.sr, channels: 1)[0]
  progress(10)
  let model = loadModel("BasicPitch.mlpackage", units: .all)
  let olapLen = BP.overlapFrames * BP.hop, hopSize = BP.nSamples - olapLen
  let padded = [Float](repeating: 0, count: olapLen / 2) + audio
  var note = [[Float]](), onset = [[Float]](), contour = [[Float]]()
  let nOlap = BP.overlapFrames / 2
  var i = 0
  let nWin = max(1, (padded.count + hopSize - 1) / hopSize)
  var w = 0
  while i < padded.count {
    var win = Array(padded[i..<min(padded.count, i + BP.nSamples)])
    if win.count < BP.nSamples { win += [Float](repeating: 0, count: BP.nSamples - win.count) }
    guard let arr = try? MLMultiArray(shape: [1, NSNumber(value: BP.nSamples), 1], dataType: .float32) else { fail("array") }
    let p = arr.dataPointer.bindMemory(to: Float.self, capacity: BP.nSamples)
    for k in 0..<BP.nSamples { p[k] = win[k] }
    guard let res = try? model.prediction(from: MLDictionaryFeatureProvider(dictionary: ["input_2": arr])) else { fail("prediction") }
    func rows(_ name: String) -> [[Float]] {
      let m = res.featureValue(for: name)!.multiArrayValue!
      let t = m.shape[1].intValue, f = m.shape[2].intValue
      let s1 = m.strides[1].intValue, s2 = m.strides[2].intValue
      var out = [[Float]]()
      let isF32 = m.dataType == .float32
      let fp = m.dataPointer.bindMemory(to: Float.self, capacity: 1)
      for r in nOlap..<(t - nOlap) {
        var row = [Float](repeating: 0, count: f)
        for c in 0..<f {
          row[c] = isF32 ? fp[r * s1 + c * s2] : m[[0, NSNumber(value: r), NSNumber(value: c)]].floatValue
        }
        out.append(row)
      }
      return out
    }
    note += rows("Identity_1"); onset += rows("Identity_2"); contour += rows("Identity")
    i += hopSize; w += 1
    progress(10 + 70 * Double(w) / Double(nWin))
  }
  let framesPerWin = BP.annotFrames - BP.overlapFrames
  let nExpected = Int(Double(audio.count) / Double(hopSize) * Double(framesPerWin))
  if note.count > nExpected { note.removeLast(note.count - nExpected); onset.removeLast(onset.count - nExpected); contour.removeLast(contour.count - nExpected) }
  let minLen = Int((minMs / 1000 * (BP.sr / Double(BP.hop))).rounded())
  var events = notesPolyphonic(frames: note, onsets: onset, onsetT: onsetT, frameT: frameT, minLen: minLen, minHz: minHz, maxHz: maxHz)
  progress(90)
  let bends = pitchBends(contour, events)
  let times = framesToTime(contour.count)
  // drop_overlapping_pitch_bends (rendezve, ahogy a Pythonban)
  var ev: [(Double, Double, Int, Float, [Int]?)] = []
  for (k, e) in events.enumerated() { ev.append((times[e.0], times[min(e.1, times.count - 1)], e.2, e.3, bends[k])) }
  ev.sort { a, b in a.0 != b.0 ? a.0 < b.0 : (a.1 != b.1 ? a.1 < b.1 : (a.2 != b.2 ? a.2 < b.2 : a.3 < b.3)) }
  if ev.count > 1 {
    for x in 0..<(ev.count - 1) {
      for y in (x + 1)..<ev.count {
        if ev[y].0 >= ev[x].1 { break }
        ev[x].4 = nil; ev[y].4 = nil
      }
    }
  }
  events.removeAll()
  var lines = [String]()
  for e in ev {
    let vel = Int((127 * Double(e.3)).rounded())
    lines.append(String(format: "N %.6f %.6f %ld %ld", e.0, e.1, e.2, max(1, min(127, vel))))
    if let b = e.4, b.count > 0 {
      for (j, v) in b.enumerated() {
        let t = b.count == 1 ? e.0 : e.0 + (e.1 - e.0) * Double(j) / Double(b.count - 1)
        var tick = Int((Double(v) * 4096.0 / 3.0).rounded())
        tick = max(-8192, min(8191, tick))
        lines.append(String(format: "B %.6f %ld", t, tick))
      }
    }
  }
  do { try (lines.joined(separator: "\n") + "\n").write(toFile: outPath, atomically: true, encoding: .utf8) } catch { fail("write output") }
  progress(100)
  print("OK \(ev.count)")
}

func framesToTime(_ n: Int) -> [Double] {
  let winOffset = (Double(BP.hop) / BP.sr) * (Double(BP.annotFrames) - Double(BP.nSamples) / Double(BP.hop)) + BP.magic
  return (0..<n).map { k in Double(k * BP.hop) / BP.sr - winOffset * floor(Double(k) / Double(BP.annotFrames)) }
}

func notesPolyphonic(frames fr: [[Float]], onsets on0: [[Float]], onsetT: Float, frameT: Float, minLen: Int, minHz: Double, maxHz: Double) -> [(Int, Int, Int, Float)] {
  let n = fr.count
  if n == 0 { return [] }
  let nf = fr[0].count
  var frames = fr, onsets = on0
  // constrain_frequency
  func hzToIdx(_ hz: Double) -> Int { Int((12 * log2(hz / 440) + 69).rounded()) - BP.midiOffset }
  if maxHz > 0 { let mx = max(0, hzToIdx(maxHz)); if mx < nf { for t in 0..<n { for f in mx..<nf { frames[t][f] = 0; onsets[t][f] = 0 } } } }
  if minHz > 0 { let mn = min(nf, max(0, hzToIdx(minHz))); if mn > 0 { for t in 0..<n { for f in 0..<mn { frames[t][f] = 0; onsets[t][f] = 0 } } } }
  // get_infered_onsets (n_diff = 2)
  var diff = [[Float]](repeating: [Float](repeating: 0, count: nf), count: n)
  var maxDiff: Float = 0, maxOn: Float = 0
  for t in 0..<n {
    for f in 0..<nf {
      let d1 = frames[t][f] - (t >= 1 ? frames[t - 1][f] : 0)
      let d2 = frames[t][f] - (t >= 2 ? frames[t - 2][f] : 0)
      var d = min(d1, d2); if d < 0 { d = 0 }
      if t < 2 { d = 0 }
      diff[t][f] = d; if d > maxDiff { maxDiff = d }
      if onsets[t][f] > maxOn { maxOn = onsets[t][f] }
    }
  }
  if maxDiff > 0 { for t in 0..<n { for f in 0..<nf { onsets[t][f] = max(onsets[t][f], maxOn * diff[t][f] / maxDiff) } } }
  // csúcsok időben (argrelmax, axis 0) és küszöb
  var onsetIdx = [(Int, Int)]()
  if n >= 3 { for t in 1..<(n - 1) { for f in 0..<nf { let v = onsets[t][f]; if v > onsets[t - 1][f] && v > onsets[t + 1][f] && v >= onsetT { onsetIdx.append((t, f)) } } } }
  onsetIdx.reverse()
  var energy = frames
  var notes = [(Int, Int, Int, Float)]()
  func meanAmp(_ a: Int, _ b: Int, _ f: Int) -> Float { var s: Float = 0; for t in a..<b { s += frames[t][f] }; return s / Float(max(1, b - a)) }
  for (start, f) in onsetIdx {
    if start >= n - 1 { continue }
    var i = start + 1, k = 0
    while i < n - 1 && k < BP.energyTol { if energy[i][f] < frameT { k += 1 } else { k = 0 }; i += 1 }
    i -= k
    if i - start <= minLen { continue }
    for t in start..<i { energy[t][f] = 0; if f < BP.maxFreqIdx { energy[t][f + 1] = 0 }; if f > 0 { energy[t][f - 1] = 0 } }
    notes.append((start, i, f + BP.midiOffset, meanAmp(start, i, f)))
  }
  // melodia trick
  while true {
    var best: Float = -1, bt = 0, bf = 0
    for t in 0..<n { for f in 0..<nf { if energy[t][f] > best { best = energy[t][f]; bt = t; bf = f } } }
    if best <= frameT { break }
    let f = bf
    energy[bt][f] = 0
    var i = bt + 1, k = 0
    while i < n - 1 && k < BP.energyTol {
      if energy[i][f] < frameT { k += 1 } else { k = 0 }
      energy[i][f] = 0; if f < BP.maxFreqIdx { energy[i][f + 1] = 0 }; if f > 0 { energy[i][f - 1] = 0 }
      i += 1
    }
    let iEnd = i - 1 - k
    i = bt - 1; k = 0
    while i > 0 && k < BP.energyTol {
      if energy[i][f] < frameT { k += 1 } else { k = 0 }
      energy[i][f] = 0; if f < BP.maxFreqIdx { energy[i][f + 1] = 0 }; if f > 0 { energy[i][f - 1] = 0 }
      i -= 1
    }
    let iStart = i + 1 + k
    if iEnd - iStart <= minLen { continue }
    notes.append((iStart, iEnd, f + BP.midiOffset, meanAmp(iStart, iEnd, f)))
  }
  return notes
}

func pitchBends(_ contours: [[Float]], _ notes: [(Int, Int, Int, Float)]) -> [[Int]?] {
  let tol = 25, wl = tol * 2 + 1, nBins = 88 * 3
  let gauss = (0..<wl).map { Float(exp(-0.5 * pow(Double($0 - tol) / 5.0, 2))) }
  var out = [[Int]?]()
  for (s, e, pitch, _) in notes {
    let hz = 440 * pow(2, (Double(pitch) - 69) / 12)
    let fi = Int((12.0 * 3.0 * log2(hz / 27.5)).rounded())
    let f0 = max(fi - tol, 0), f1 = min(nBins, fi + tol + 1)
    let g0 = max(0, tol - fi)
    let shift = tol - max(0, tol - fi)
    var bends = [Int]()
    if s < e {
      for t in s..<min(e, contours.count) {
        var best: Float = -1, bi = 0
        for c in f0..<f1 { let v = contours[t][c] * gauss[g0 + (c - f0)]; if v > best { best = v; bi = c - f0 } }
        bends.append(bi - shift)
      }
    }
    out.append(bends)
  }
  return out
}

// ======================================================================= STEMS (HTDemucs 6s)
// A Core ML modell a Demucs "magja": bemenet a szegmens STFT-je (CaC) és hullámformája, kimenet a 6 forrás
// spektrogramja és időtartománybeli része. Az STFT / iSTFT és a szegmensek átlapolt összefűzése itt történik,
// a demucs 4.1 (htdemucs.py _spec/_ispec, apply.py apply_model, spec.py) pontos átültetéseként.
enum DM {
  static let sr = 44100.0, nfft = 4096, hop = 1024, seg = 343980, bins = 2048
  static let le = (seg + hop - 1) / hop          // 336
  static let pad = hop / 2 * 3                   // 1536
  static let sources = ["drums", "bass", "other", "vocals", "guitar", "piano"]
}

// egyszerű, saját radix-2 komplex FFT (N = 4096); sign = -1 előre, +1 vissza (skálázás nélkül)
final class FFT {
  let n: Int, logn: Int
  var cosT: [Double], sinT: [Double], rev: [Int]
  init(_ n: Int) {
    self.n = n; var l = 0; while (1 << l) < n { l += 1 }; logn = l
    cosT = (0..<(n / 2)).map { cos(2 * Double.pi * Double($0) / Double(n)) }
    sinT = (0..<(n / 2)).map { sin(2 * Double.pi * Double($0) / Double(n)) }
    rev = (0..<n).map { i in var r = 0, x = i; for _ in 0..<l { r = (r << 1) | (x & 1); x >>= 1 }; return r }
  }
  func run(_ re: inout [Double], _ im: inout [Double], sign: Double) {
    for i in 0..<n { let j = rev[i]; if j > i { re.swapAt(i, j); im.swapAt(i, j) } }
    var size = 2
    while size <= n {
      let half = size / 2, step = n / size
      var start = 0
      while start < n {
        var k = 0
        for j in start..<(start + half) {
          let wr = cosT[k], wi = sign * sinT[k]
          let tr = re[j + half] * wr - im[j + half] * wi
          let ti = re[j + half] * wi + im[j + half] * wr
          re[j + half] = re[j] - tr; im[j + half] = im[j] - ti
          re[j] += tr; im[j] += ti
          k += step
        }
        start += size
      }
      size <<= 1
    }
  }
}
let hann: [Double] = (0..<DM.nfft).map { 0.5 - 0.5 * cos(2 * Double.pi * Double($0) / Double(DM.nfft)) }   // torch.hann_window (periodic)

// torch "reflect" padding (az él mintája nélkül)
func reflectPad(_ x: [Float], _ l: Int, _ r: Int) -> [Float] {
  let n = x.count
  var out = [Float](repeating: 0, count: n + l + r)
  for i in 0..<(n + l + r) {
    var j = i - l
    while j < 0 || j >= n { if j < 0 { j = -j } ; if j >= n { j = 2 * (n - 1) - j } }
    out[i] = x[j]
  }
  return out
}

// _spec: egy csatorna → [bin][frame] komplex (2048 × 336), normalized = 1/sqrt(nfft)
func specChannel(_ x: [Float], _ fft: FFT) -> (re: [Float], im: [Float]) {
  let L = x.count
  let p1 = reflectPad(x, DM.pad, DM.pad + DM.le * DM.hop - L)
  let p2 = reflectPad(p1, DM.nfft / 2, DM.nfft / 2)              // center = True
  var outRe = [Float](repeating: 0, count: DM.bins * DM.le), outIm = outRe
  let norm = 1.0 / sqrt(Double(DM.nfft))
  var re = [Double](repeating: 0, count: DM.nfft), im = re
  for f in 0..<DM.le {
    let frame = f + 2
    let st = frame * DM.hop
    for n in 0..<DM.nfft { re[n] = Double(p2[st + n]) * hann[n]; im[n] = 0 }
    fft.run(&re, &im, sign: -1)
    for b in 0..<DM.bins { outRe[b * DM.le + f] = Float(re[b] * norm); outIm[b * DM.le + f] = Float(im[b] * norm) }
  }
  return (outRe, outIm)
}

// _ispec: [bin][frame] komplex (2048 × 336) → L minta
func ispecChannel(re zr: [Float], im zi: [Float], length L: Int, _ fft: FFT) -> [Float] {
  let frames = DM.le + 4
  let total = DM.hop * DM.le + 2 * DM.pad                          // istft length (le)
  let padded = total + DM.nfft                                     // center miatti teljes hossz
  var y = [Double](repeating: 0, count: (frames - 1) * DM.hop + DM.nfft), env = y
  var re = [Double](repeating: 0, count: DM.nfft), im = re
  let scale = sqrt(Double(DM.nfft)) / Double(DM.nfft)               // normalized istft: × sqrt(N), irfft: / N
  for j in 0..<frames {
    let f = j - 2
    for k in 0..<DM.nfft { re[k] = 0; im[k] = 0 }
    if f >= 0 && f < DM.le {
      for b in 0..<DM.bins { re[b] = Double(zr[b * DM.le + f]); im[b] = Double(zi[b * DM.le + f]) }
      re[0] = re[0]; im[0] = 0                                     // onesided: DC képzetes része elhagyva (irfft)
      for b in 1..<DM.bins { re[DM.nfft - b] = re[b]; im[DM.nfft - b] = -im[b] }
      re[DM.bins] = 0; im[DM.bins] = 0                             // Nyquist (nullával kiegészítve)
      fft.run(&re, &im, sign: 1)
    }
    let st = j * DM.hop
    for n in 0..<DM.nfft {
      y[st + n] += re[n] * scale * hann[n]
      env[st + n] += hann[n] * hann[n]
    }
  }
  _ = padded
  var out = [Float](repeating: 0, count: L)
  for i in 0..<L {
    let t = i + DM.pad + DM.nfft / 2
    out[i] = env[t] > 1e-11 ? Float(y[t] / env[t]) : 0
  }
  return out
}

func readHalfOrFloat(_ m: MLMultiArray) -> [Float] {
  let count = m.count
  var out = [Float](repeating: 0, count: count)
  if m.dataType == .float32 {
    let p = m.dataPointer.bindMemory(to: Float.self, capacity: count)
    for i in 0..<count { out[i] = p[i] }
  } else {
    var src = vImage_Buffer(data: m.dataPointer, height: 1, width: vImagePixelCount(count), rowBytes: count * 2)
    out.withUnsafeMutableBytes { dst in
      var d = vImage_Buffer(data: dst.baseAddress, height: 1, width: vImagePixelCount(count), rowBytes: count * 4)
      _ = vImageConvert_Planar16FtoPlanarF(&src, &d, 0)
    }
  }
  return out
}

// STFT → iSTFT visszaállítás próbája (a build után fut le). The method itself drops the topmost frequency bin and cannot
// restore the outer edges of a segment (the overlap of the segments covers them), so the test uses tones and leaves the edges out.
func selftest() {
  let fft = FFT(DM.nfft)
  let x = (0..<DM.seg).map { i -> Float in
    let t = Double(i); return Float(0.3 * sin(t * 0.01) + 0.2 * sin(t * 0.31) + 0.1 * sin(t * 1.7)) }
  let z = specChannel(x, fft)
  let y = ispecChannel(re: z.re, im: z.im, length: DM.seg, fft)
  var err: Float = 0
  for i in DM.nfft..<(DM.seg - DM.nfft) { err = max(err, abs(x[i] - y[i])) }
  print(String(format: "selftest stft/istft maxerr %.3e %@", err, err < 1e-4 ? "OK" : "FAIL"))
}

func stemsCommand(_ a: [String]) {
  guard a.count >= 4 else { fail("usage: flow_ai stems <audio> <out_dir> [start] [len]") }
  let path = a[2], outDir = a[3]
  let start = a.count > 4 ? Double(a[4]) ?? 0 : 0
  let len = a.count > 5 ? Double(a[5]) ?? 0 : 0
  progress(1)
  var wav = readAudio(path, start: start, length: len, rate: DM.sr, channels: 2)
  let N = wav[0].count
  if N < 1024 { fail("audio too short") }
  // globális normalizálás (separate.py: ref = csatornák átlaga)
  var mean = 0.0
  for i in 0..<N { mean += Double(wav[0][i] + wav[1][i]) / 2 }
  mean /= Double(N)
  var v = 0.0
  for i in 0..<N { let d = Double(wav[0][i] + wav[1][i]) / 2 - mean; v += d * d }
  let std = max(1e-8, sqrt(v / Double(max(1, N - 1))))
  for c in 0..<2 { for i in 0..<N { wav[c][i] = Float((Double(wav[c][i]) - mean) / std) } }
  progress(3)
  let model = loadModel("HTDemucs6s.mlpackage", units: .cpuAndGPU)
  var specName = "", timeName = ""
  for (nm, d) in model.modelDescription.outputDescriptionsByName {
    if let c = d.multiArrayConstraint { if c.shape.count == 5 { specName = nm } else { timeName = nm } }
  }
  if specName == "" || timeName == "" { fail("unexpected model outputs") }
  let fft = FFT(DM.nfft)
  let S = DM.sources.count
  var out = [[[Float]]](repeating: [[Float]](repeating: [Float](repeating: 0, count: N), count: 2), count: S)
  var sumW = [Float](repeating: 0, count: N)
  let stride = Int(0.75 * Double(DM.seg))
  let half = DM.seg / 2
  let maxW = Float(half)
  var weight = [Float](repeating: 0, count: DM.seg)
  for k in 0..<half { weight[k] = Float(k + 1) / maxW }
  for k in half..<DM.seg { weight[k] = Float(DM.seg - k) / maxW }
  let offsets = Array(Swift.stride(from: 0, to: N, by: stride))
  for (oi, off) in offsets.enumerated() {
    let cl = min(DM.seg, N - off)
    let delta = DM.seg - cl
    let s0 = off - delta / 2
    var seg = [[Float]](repeating: [Float](repeating: 0, count: DM.seg), count: 2)
    for c in 0..<2 { for k in 0..<DM.seg { let j = s0 + k; if j >= 0 && j < N { seg[c][k] = wav[c][j] } } }
    // bemenetek
    guard let mag = try? MLMultiArray(shape: [1, 4, NSNumber(value: DM.bins), NSNumber(value: DM.le)], dataType: .float32),
          let mix = try? MLMultiArray(shape: [1, 2, NSNumber(value: DM.seg)], dataType: .float32) else { fail("array") }
    let mp = mag.dataPointer.bindMemory(to: Float.self, capacity: 4 * DM.bins * DM.le)
    for c in 0..<2 {
      let z = specChannel(seg[c], fft)
      let baseR = (c * 2) * DM.bins * DM.le, baseI = (c * 2 + 1) * DM.bins * DM.le
      for i in 0..<(DM.bins * DM.le) { mp[baseR + i] = z.re[i]; mp[baseI + i] = z.im[i] }
    }
    let xp = mix.dataPointer.bindMemory(to: Float.self, capacity: 2 * DM.seg)
    for c in 0..<2 { for k in 0..<DM.seg { xp[c * DM.seg + k] = seg[c][k] } }
    guard let res = try? model.prediction(from: MLDictionaryFeatureProvider(dictionary: ["mag": mag, "mix": mix])) else { fail("prediction") }
    let spec = readHalfOrFloat(res.featureValue(for: specName)!.multiArrayValue!)
    let tim = readHalfOrFloat(res.featureValue(for: timeName)!.multiArrayValue!)
    let trim = delta / 2
    for s in 0..<S {
      for c in 0..<2 {
        let baseR = ((s * 4) + c * 2) * DM.bins * DM.le, baseI = baseR + DM.bins * DM.le
        let zr = Array(spec[baseR..<(baseR + DM.bins * DM.le)]), zi = Array(spec[baseI..<(baseI + DM.bins * DM.le)])
        let y = ispecChannel(re: zr, im: zi, length: DM.seg, fft)
        let tb = (s * 2 + c) * DM.seg
        for k in 0..<cl {
          let src = k + trim
          let val = y[src] + tim[tb + src]
          out[s][c][off + k] += weight[k] * val
        }
      }
    }
    for k in 0..<cl { sumW[off + k] += weight[k] }
    progress(5 + 90 * Double(oi + 1) / Double(offsets.count))
  }
  // vissza a normalizálásból, mentés (float WAV, 44,1 kHz)
  try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)
  guard let fmt = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: DM.sr, channels: 2, interleaved: false) else { fail("format") }
  for s in 0..<S {
    let url = URL(fileURLWithPath: outDir).appendingPathComponent(DM.sources[s] + ".wav")
    guard let file = try? AVAudioFile(forWriting: url, settings: [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: DM.sr, AVNumberOfChannelsKey: 2,
                                                                   AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true, AVLinearPCMIsNonInterleaved: false],
                                      commonFormat: .pcmFormatFloat32, interleaved: false) else { fail("cannot write \(url.path)") }
    let chunk = 65536
    var pos = 0
    while pos < N {
      let n = min(chunk, N - pos)
      let buf = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: AVAudioFrameCount(n))!
      buf.frameLength = AVAudioFrameCount(n)
      for c in 0..<2 {
        let d = buf.floatChannelData![c]
        for k in 0..<n { let i = pos + k; d[k] = Float(Double(out[s][c][i] / max(sumW[i], 1e-9)) * std + mean) }
      }
      do { try file.write(from: buf) } catch { fail("write \(DM.sources[s])") }
      pos += n
    }
  }
  progress(100)
  print("OK \(S)")
}


// ======================================================================= CLASSIFY (YAMNet)
// 16 kHz mono · 25 ms Hann window (400) · 10 ms hop (160) · |FFT 512| · 64 mel bands (125–7500 Hz) · log(mel + 0.001)
// · 96-frame patches every 48 frames → YAMNet (Core ML) → 521 AudioSet scores per patch.
func classifyCommand(_ a: [String]) {
  guard a.count >= 3 else { fail("usage: flow_ai classify <audio> [start] [len]") }
  let start = a.count > 3 ? Double(a[3]) ?? 0 : 0
  let len = a.count > 4 ? Double(a[4]) ?? 0 : 0
  progress(1)
  let x = readAudio(a[2], start: start, length: len, rate: 16000, channels: 1)[0]
  progress(20)
  // mel matrix 64 × 257 (float32, little-endian), taken from the published YAMNet model
  guard let melData = try? Data(contentsOf: modelURL("YAMNet_mel.bin")), melData.count == 64 * 257 * 4 else { fail("mel matrix missing") }
  var mel = [Float](repeating: 0, count: 64 * 257)
  _ = mel.withUnsafeMutableBytes { melData.copyBytes(to: $0) }
  let win = (0..<400).map { 0.5 - 0.5 * cos(2 * Double.pi * Double($0) / 400.0) }
  let fft = FFT(512)
  let nFr = x.count >= 400 ? 1 + (x.count - 400) / 160 : 0
  var logmel = [[Float]](), frameDb = [Float]()
  var specSum = [Double](repeating: 0, count: 257)
  var re = [Double](repeating: 0, count: 512), im = [Double](repeating: 0, count: 512)
  for f in 0..<nFr {
    var e = 0.0
    for i in 0..<512 {
      if i < 400 { let v = Double(x[f * 160 + i]); re[i] = v * win[i]; e += v * v } else { re[i] = 0 }
      im[i] = 0
    }
    fft.run(&re, &im, sign: -1)
    var mag = [Float](repeating: 0, count: 257)
    for k in 0..<257 { let m = (re[k] * re[k] + im[k] * im[k]).squareRoot(); mag[k] = Float(m); specSum[k] += m * m }
    var row = [Float](repeating: 0, count: 64)
    for b in 0..<64 {
      var acc: Float = 0
      for k in 0..<257 { acc += mel[b * 257 + k] * mag[k] }
      row[b] = log(acc + 0.001)
    }
    logmel.append(row)
    frameDb.append(Float(10 * log10(e / 400 + 1e-12)))
  }
  // spectral features of the whole range (for kick / snare / cymbals, DI / amp …)
  var tot = 0.0, cen = 0.0, low = 0.0, high = 0.0
  for k in 0..<257 {
    let hz = Double(k) * 16000 / 512
    tot += specSum[k]; cen += hz * specSum[k]
    if hz < 150 { low += specSum[k] }
    if hz > 4000 { high += specSum[k] }
  }
  let highRatio = tot > 0 ? high / tot : 0
  let centroid = tot > 0 ? cen / tot : 0
  let lowRatio = tot > 0 ? low / tot : 0
  let rms = frameDb.isEmpty ? -120 : 10 * log10(frameDb.map { pow(10, Double($0) / 10) }.reduce(0, +) / Double(frameDb.count) + 1e-12)
  // patches (shorter audio: padded with silence, like the reference)
  let pad = [Float](repeating: log(0.001), count: 64)
  while logmel.count < 96 { logmel.append(pad); frameDb.append(-120) }
  var starts = [Int](); var s0 = 0
  while s0 + 96 <= logmel.count { starts.append(s0); s0 += 48 }
  let loud = frameDb.max() ?? -120
  let model = loadModel("YAMNet.mlpackage", units: .all)
  var sum = [Double](repeating: 0, count: 521), mx = [Double](repeating: 0, count: 521)
  var used = 0
  for (pi, st) in starts.enumerated() {
    let pdB = frameDb[st..<(st + 96)].reduce(-120) { max($0, $1) }
    if pdB < max(-60, loud - 40) { continue }            // silent patch (or 40 dB below the loudest part): skipped
    guard let arr = try? MLMultiArray(shape: [1, 1, 96, 64], dataType: .float32) else { fail("array") }
    let p = arr.dataPointer.bindMemory(to: Float.self, capacity: 96 * 64)
    for r in 0..<96 { for c in 0..<64 { p[r * 64 + c] = logmel[st + r][c] } }
    guard let res = try? model.prediction(from: MLDictionaryFeatureProvider(dictionary: ["patch": arr])),
          let out = res.featureValue(for: "scores")?.multiArrayValue else { fail("prediction") }
    let sc = readHalfOrFloat(out)
    for k in 0..<min(521, sc.count) { sum[k] += Double(sc[k]); mx[k] = max(mx[k], Double(sc[k])) }
    used += 1
    progress(20 + 78 * Double(pi + 1) / Double(starts.count))
  }
  print(String(format: "F %.1f %.0f %.4f %.4f %d", rms, centroid, lowRatio, highRatio, used))
  if used > 0 {
    let order = (0..<521).sorted { sum[$0] > sum[$1] }
    for k in order.prefix(30) { print(String(format: "C %d %.4f %.4f", k, sum[k] / Double(used), mx[k])) }
  }
  progress(100)
}

let args = CommandLine.arguments
guard args.count >= 2 else { fail("usage: flow_ai midi|stems|classify …") }
switch args[1] {
case "midi": midiCommand(args)
case "stems": stemsCommand(args)
case "classify": classifyCommand(args)
case "version": print("flow_ai 1")
case "selftest": selftest()
default: fail("unknown command \(args[1])")
}

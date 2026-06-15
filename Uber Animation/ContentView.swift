//
//  ContentView.swift
//  Uber Animation
//
//  "Cancel Shield" — autonomous Uber iOS concept film (~37s loop).
//  One story: booking confirmed → driver stalls → Shield arms → driver cancels
//  → backup PROMOTES itself into the driver slot → designed exit card.
//  Uber Base motion: timingCurve(0.2, 0.8, 0.4, 1), zero bounce.
//  Type: Uber Move Text (bundled OTF, runtime-registered; falls back to SF Pro).
//
//  Debug: SIMCTL_CHILD_FILM_SPEED=4 plays the film 4× faster.
//

import SwiftUI
import CoreText
#if canImport(UIKit)
import UIKit
#endif

// MARK: - Tokens

enum UberColor {
    static let sheet         = Color(hex: 0x0D0D0D)
    static let card          = Color(hex: 0x1F1F1F)
    static let chip          = Color(hex: 0x2B2B2B)
    static let divider       = Color.white.opacity(0.08)
    static let textSecondary = Color(hex: 0xA6A6A6)
    static let textTertiary  = Color(hex: 0x757575)
    static let green         = Color(hex: 0x06C167)
    static let amber         = Color(hex: 0xFFC043)
    static let red           = Color(hex: 0xE11900)
    static let blue          = Color(hex: 0x276EF1)
    static let mapBG         = Color(hex: 0x1A1D21)
    static let mapBlock      = Color(hex: 0x22262B)
    static let mapRoad       = Color(hex: 0x2E3338)
    static let mapWater      = Color(hex: 0x1E2A33)
}

extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

extension Animation {
    /// Uber Base standard curve — fast, flat, confident. No bounce, ever.
    static func uber(_ duration: Double) -> Animation {
        .timingCurve(0.2, 0.8, 0.4, 1, duration: duration)
    }
}

// MARK: - Uber Move Text

enum MoveWeight { case regular, medium, bold }

enum UberType {
    static let registered: Bool = {
        var ok = false
        for name in ["UberMoveTextRegular", "UberMoveTextMedium", "UberMoveTextBold"] {
            if let url = Bundle.main.url(forResource: name, withExtension: "otf") {
                if CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil) { ok = true }
            }
        }
        print("UberType: Move Text registered = \(ok)")
        return ok
    }()

    static func font(_ size: CGFloat, _ weight: MoveWeight) -> Font {
        guard registered else {
            switch weight {
            case .regular: return .system(size: size)
            case .medium:  return .system(size: size, weight: .medium)
            case .bold:    return .system(size: size, weight: .bold)
            }
        }
        switch weight {
        case .regular: return .custom("UberMoveText-Regular", size: size)
        case .medium:  return .custom("UberMoveText-Medium", size: size)
        case .bold:    return .custom("UberMoveText-Bold", size: size)
        }
    }
}

func uberFont(_ size: CGFloat, _ weight: MoveWeight = .regular) -> Font {
    UberType.font(size, weight)
}

// MARK: - Model

struct Driver: Identifiable, Equatable {
    let id: String
    let name: String
    let rating: String
    let vehicle: String
    let plate: String
    let initials: String
    let photoTint: Color
}

let ramesh = Driver(
    id: "ramesh", name: "Ramesh", rating: "4.7", vehicle: "White Maruti Suzuki Dzire",
    plate: "MP 04 AB 1234", initials: "RK", photoTint: Color(hex: 0x5B4B3A)
)
let suresh = Driver(
    id: "suresh", name: "Suresh", rating: "4.8", vehicle: "White Maruti Suzuki Swift Dzire",
    plate: "MP 04 CD 5678", initials: "SP", photoTint: Color(hex: 0x3A4B5B)
)

enum Confidence: Int {
    case high = 3, medium = 2, low = 1
    var color: Color {
        switch self {
        case .high: UberColor.green
        case .medium: UberColor.amber
        case .low: UberColor.red
        }
    }
}

enum Phase: Int, Comparable {
    case matching, assigned, driving, stalled, watching, armed
    case cancelledFlash, promote, rescued, arriving, endCard, fadeOut

    static func < (a: Phase, b: Phase) -> Bool { a.rawValue < b.rawValue }
}

// MARK: - Map geometry (normalized)

/// Ramesh's route: car start → pickup. Car travels index 0 → end.
let primaryRoute: [CGPoint] = [
    CGPoint(x: 0.24, y: 0.14),
    CGPoint(x: 0.24, y: 0.22),
    CGPoint(x: 0.38, y: 0.22),
    CGPoint(x: 0.38, y: 0.34),
    CGPoint(x: 0.56, y: 0.34),
    CGPoint(x: 0.56, y: 0.45),
]
/// Suresh's route: held position → pickup.
let backupRoute: [CGPoint] = [
    CGPoint(x: 0.78, y: 0.30),
    CGPoint(x: 0.70, y: 0.30),
    CGPoint(x: 0.70, y: 0.38),
    CGPoint(x: 0.56, y: 0.38),
    CGPoint(x: 0.56, y: 0.45),
]
let pickupPoint = CGPoint(x: 0.56, y: 0.45)

func polylinePoint(_ pts: [CGPoint], at t: CGFloat) -> (point: CGPoint, heading: Angle) {
    guard pts.count > 1 else { return (pts.first ?? .zero, .zero) }
    var lengths: [CGFloat] = []
    var total: CGFloat = 0
    for i in 0..<(pts.count - 1) {
        let d = hypot(pts[i + 1].x - pts[i].x, pts[i + 1].y - pts[i].y)
        lengths.append(d)
        total += d
    }
    var remaining = max(0, min(1, t)) * total
    for i in 0..<lengths.count {
        if remaining <= lengths[i] || i == lengths.count - 1 {
            let f = lengths[i] == 0 ? 0 : remaining / lengths[i]
            let a = pts[i], b = pts[i + 1]
            let p = CGPoint(x: a.x + (b.x - a.x) * f, y: a.y + (b.y - a.y) * f)
            let h = Angle(radians: atan2(Double(b.y - a.y), Double(b.x - a.x)))
            return (p, h)
        }
        remaining -= lengths[i]
    }
    return (pts.last!, .zero)
}

struct PolylineShape: Shape {
    let points: [CGPoint]
    func path(in rect: CGRect) -> Path {
        var p = Path()
        guard let first = points.first else { return p }
        p.move(to: CGPoint(x: first.x * rect.width, y: first.y * rect.height))
        for pt in points.dropFirst() {
            p.addLine(to: CGPoint(x: pt.x * rect.width, y: pt.y * rect.height))
        }
        return p
    }
}

/// Positions content along a polyline; SwiftUI interpolates `progress` through the path.
struct AlongPath: ViewModifier, Animatable {
    var progress: CGFloat
    let points: [CGPoint]
    let size: CGSize
    let rotates: Bool

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        let s = polylinePoint(points, at: progress)
        content
            .rotationEffect(rotates ? s.heading + .degrees(90) : .zero)
            .position(x: s.point.x * size.width, y: s.point.y * size.height)
    }
}

// MARK: - Root

struct ContentView: View {
    private static let speed: Double = {
        max(0.25, Double(ProcessInfo.processInfo.environment["FILM_SPEED"] ?? "") ?? 1)
    }()

    @State private var phase: Phase = .matching
    @State private var routeDrawn: CGFloat = 0       // primary route draw-on (0→1)
    @State private var routeProgress: CGFloat = 0    // Ramesh along route
    @State private var backupDrawn: CGFloat = 0      // backup route draw-on
    @State private var backupProgress: CGFloat = 0   // Suresh along backup route
    @State private var displayedEta = 3
    @State private var callChip = false
    @State private var pulseDim = false
    @State private var badgeScale: CGFloat = 1
    @State private var cashShown = false
    @State private var cashAmount = 0
    @State private var toastVisible = false
    @State private var cancelBanner = false      // honesty chip, exits before the rise
    @State private var promoteSettled = false    // header/label swap AFTER the row lands
    @State private var fadeBlack: Double = 1         // film starts from black
    @State private var paused = false
    @State private var take = 0                       // restart token

    @State private var filmTask: Task<Void, Never>?
    @Namespace private var promoteNS

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var confidence: Confidence {
        switch phase {
        case .matching, .assigned, .driving, .stalled: .high
        case .watching: .medium
        case .armed, .cancelledFlash: .low
        case .promote, .rescued, .arriving, .endCard, .fadeOut: .high
        }
    }

    private var activeDriver: Driver { phase >= .promote ? suresh : ramesh }

    // Map camera per phase — locked still during the hero beat.
    private var cameraScale: CGFloat {
        switch phase {
        case .matching: 1.0
        case .assigned: 1.0
        case .driving: 1.04
        case .stalled, .watching, .armed, .cancelledFlash: 1.02
        case .promote, .rescued: 1.08
        case .arriving, .endCard, .fadeOut: 1.04
        }
    }
    private var cameraOffset: CGSize {
        switch phase {
        case .driving: CGSize(width: 8, height: 6)
        case .promote, .rescued: CGSize(width: -28, height: 14)
        case .arriving: CGSize(width: -10, height: 8)
        default: .zero
        }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            MapLayer(
                phase: phase,
                routeDrawn: routeDrawn,
                routeProgress: routeProgress,
                backupDrawn: backupDrawn,
                backupProgress: backupProgress,
                callChip: callChip,
                reduceMotion: reduceMotion
            )
            .scaleEffect(cameraScale)
            .offset(cameraOffset)
            .animation(reduceMotion ? .none : .uber(1.4), value: cameraScale)
            .animation(reduceMotion ? .none : .uber(1.4), value: cameraOffset)
            .blur(radius: phase == .endCard ? 10 : 0)
            .overlay(Color.black.opacity(phase == .endCard ? 0.4 : 0))
            .animation(.uber(0.4), value: phase == .endCard)
            .ignoresSafeArea()

            if phase != .endCard {
                topChrome.transition(.opacity)
            }

            sheet

            TopToast(visible: toastVisible)

            filmControls

            // Loop fade
            Color.black
                .opacity(fadeBlack)
                .allowsHitTesting(false)
                .ignoresSafeArea()
        }
        .background(UberColor.mapBG)
        .preferredColorScheme(.dark)
        .onAppear { startFilm() }
        .onDisappear { filmTask?.cancel() }
    }

    // MARK: Sheet container — the anchor. One slide-up at assignment, then it only grows/shrinks.

    private var sheet: some View {
        VStack(spacing: 0) {
            Capsule()
                .fill(Color(hex: 0x3A3A3A))
                .frame(width: 36, height: 4)
                .padding(.top, 8)
                .padding(.bottom, 14)

            switch phase {
            case .matching:
                MatchingSheet()
                    .transition(.opacity)
            case .endCard, .fadeOut:
                EndCard()
                    .transition(.opacity)
            default:
                tripContent
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity)
        .background(
            UberColor.sheet,
            in: UnevenRoundedRectangle(topLeadingRadius: 16, topTrailingRadius: 16)
        )
        .animation(.uber(0.45), value: phase)
        .ignoresSafeArea(edges: .bottom)
    }

    @ViewBuilder
    private var tripContent: some View {
        VStack(spacing: 0) {
            // Cancellation honesty beat — brief, black, already handled.
            if cancelBanner {
                HStack(spacing: 8) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(UberColor.textSecondary)
                    Text("Ramesh cancelled the trip")
                        .font(uberFont(13, .medium))
                        .foregroundStyle(.white)
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(Color.black, in: RoundedRectangle(cornerRadius: 10))
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
                .transition(
                    .asymmetric(
                        insertion: .opacity.combined(with: .scale(scale: 0.97, anchor: .top)),
                        removal: .opacity.animation(.easeIn(duration: 0.15))
                    )
                )
            }

            header
                .padding(.horizontal, 16)
                .padding(.bottom, 16)

            divider

            // Driver slot — Ramesh's block, or the promoted Suresh card.
            ZStack {
                if phase >= .promote {
                    DriverBlock(driver: suresh, showsShieldBadge: true)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 14)
                        .background {
                            RoundedRectangle(cornerRadius: 12)
                                .fill(UberColor.card)
                                .opacity(phase == .promote ? 1 : 0)
                                .animation(.uber(0.3).delay(0.45), value: phase)
                        }
                        .matchedGeometryEffect(id: "promote", in: promoteNS)
                } else {
                    DriverBlock(driver: ramesh, showsShieldBadge: false)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 14)
                        .opacity(phase == .cancelledFlash ? 0.35 : 1)
                        .animation(.easeIn(duration: 0.25), value: phase == .cancelledFlash)
                        .transition(
                            reduceMotion
                                ? .opacity
                                : .offset(y: 18).combined(with: .opacity)
                                    .animation(.easeIn(duration: 0.25))
                        )
                }
            }
            .animation(.uber(0.45), value: phase >= .promote)

            ConfidenceRow(
                phase: phase,
                confidence: confidence,
                pulseDim: pulseDim,
                promoteSettled: promoteSettled
            )
            .padding(.horizontal, 16)
            .padding(.bottom, 12)

            // ₹25 Uber Cash — money you can see.
            if cashShown {
                HStack(spacing: 8) {
                    Image(systemName: "indianrupeesign.circle.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(UberColor.green)
                    Text("₹\(cashAmount) Uber Cash added for the hassle")
                        .font(uberFont(13, .medium))
                        .foregroundStyle(.white)
                        .contentTransition(.numericText(value: Double(cashAmount)))
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(UberColor.green.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
                .transition(
                    reduceMotion
                        ? .opacity
                        : .move(edge: .top).combined(with: .opacity)
                )
            }

            // Shield row — held below until it promotes itself.
            if phase == .armed || phase == .cancelledFlash {
                ShieldRow(badgeScale: badgeScale, namespace: promoteNS)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 14)
                    .transition(
                        .asymmetric(
                            insertion: .opacity.combined(with: .scale(scale: 0.97, anchor: .top)),
                            // pure fade on exit — the matched-geometry rise carries the motion
                            removal: .opacity.animation(.easeOut(duration: 0.2))
                        )
                    )
            }

            divider

            pinRow
                .padding(.horizontal, 16)
                .padding(.vertical, 14)

            divider

            actionRow
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .padding(.bottom, 10)
        }
        .animation(.uber(0.35), value: phase)
        .animation(.uber(0.3), value: cashShown)
    }

    private var divider: some View {
        Rectangle().fill(UberColor.divider).frame(height: 1)
    }

    private var headerTitle: String {
        switch phase {
        case .arriving: "Suresh is arriving"
        case .promote, .rescued: promoteSettled ? "Suresh is on the way" : "Picking you up in"
        default: "Picking you up in"
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Meet at the pickup point")
                .font(uberFont(14, .medium))
                .foregroundStyle(UberColor.textSecondary)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(headerTitle)
                    .font(uberFont(22, .bold))
                    .foregroundStyle(.white)
                    .id(headerTitle)
                    .transition(.opacity.animation(.uber(0.2)))
                Text("\(displayedEta) min")
                    .font(uberFont(22, .bold))
                    .foregroundStyle(.white)
                    .contentTransition(.numericText(value: Double(displayedEta)))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(UberColor.card, in: RoundedRectangle(cornerRadius: 6))
            }
            .animation(.uber(0.25), value: headerTitle)
            Text("Raja Bhoj Airport, Bhopal")
                .font(uberFont(13))
                .foregroundStyle(UberColor.textTertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var pinRow: some View {
        HStack {
            Text("PIN for this ride")
                .font(uberFont(15, .medium))
                .foregroundStyle(.white)
            Spacer()
            HStack(spacing: 6) {
                ForEach(Array("4271".enumerated()), id: \.offset) { _, digit in
                    Text(String(digit))
                        .font(uberFont(15, .bold))
                        .foregroundStyle(.white)
                        .frame(width: 28, height: 28)
                        .background(UberColor.chip, in: RoundedRectangle(cornerRadius: 8))
                }
            }
        }
    }

    private var actionRow: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                HStack {
                    Text("Any pickup notes?")
                        .font(uberFont(14))
                        .foregroundStyle(UberColor.textTertiary)
                    Spacer()
                }
                .padding(.horizontal, 16)
                .frame(height: 44)
                .background(UberColor.card, in: Capsule())

                Image(systemName: "phone.fill")
                    .font(.system(size: 16))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(UberColor.card, in: Circle())

                Image(systemName: "shield.fill")
                    .font(.system(size: 16))
                    .foregroundStyle(UberColor.blue)
                    .frame(width: 44, height: 44)
                    .background(UberColor.card, in: Circle())
            }
            Text("Cancel trip")
                .font(uberFont(13, .medium))
                .foregroundStyle(UberColor.textTertiary)
        }
    }

    private var topChrome: some View {
        VStack {
            HStack {
                Image(systemName: "chevron.down")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(Color.black, in: Circle())
                Spacer()
                HStack(spacing: 6) {
                    Image(systemName: "shield.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(UberColor.blue)
                    Text("Safety")
                        .font(uberFont(14, .medium))
                        .foregroundStyle(.white)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color.black, in: Capsule())
            }
            .padding(.horizontal, 16)
            Spacer()
        }
    }

    private var filmControls: some View {
        VStack {
            Spacer()
            HStack(spacing: 14) {
                Button {
                    paused.toggle()
                } label: {
                    Image(systemName: paused ? "play.fill" : "pause.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white)
                }
                Button {
                    startFilm()
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color.black.opacity(0.55), in: Capsule())
            .opacity(0.45)
            .padding(.trailing, 10)
            .padding(.bottom, 4)
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
    }

    // MARK: - Film script

    private func startFilm() {
        filmTask?.cancel()
        take += 1
        filmTask = Task { [take] in
            while !Task.isCancelled {
                await playOnce(take: take)
            }
        }
    }

    /// Sleep helper: respects FILM_SPEED and pause.
    private func beat(_ seconds: Double) async {
        let step: UInt64 = 50_000_000 // 50ms slices, so pause reacts fast
        var remaining = seconds / Self.speed
        while remaining > 0 {
            if Task.isCancelled { return }
            if paused {
                try? await Task.sleep(nanoseconds: step)
                continue
            }
            let slice = min(0.05, remaining)
            try? await Task.sleep(nanoseconds: UInt64(slice * 1_000_000_000))
            remaining -= slice
        }
    }

    @MainActor
    private func playOnce(take: Int) async {
        guard take == self.take, !Task.isCancelled else { return }

        // ---- Reset (behind black) ----
        phase = .matching
        routeDrawn = 0; routeProgress = 0
        backupDrawn = 0; backupProgress = 0
        displayedEta = 3
        callChip = false; pulseDim = false; badgeScale = 1
        cashShown = false; cashAmount = 0
        toastVisible = false
        cancelBanner = false; promoteSettled = false

        withAnimation(.easeOut(duration: 0.4)) { fadeBlack = 0 }

        // ---- 0.0 matching ----
        await beat(3.0)

        // ---- 3.0 assigned ----
        withAnimation(.uber(0.45)) { phase = .assigned }
        lightHaptic()
        await beat(0.4)
        withAnimation(.uber(0.6)) { routeDrawn = 1 }
        await beat(1.1)

        // ---- 4.5 driving ----
        withAnimation(.uber(0.45)) { phase = .driving }
        withAnimation(.linear(duration: 5.5 / Self.speed)) { routeProgress = 0.4 }
        await beat(5.5)

        // ---- 10.0 stalled — stillness IS the signal ----
        withAnimation(.uber(0.3)) { phase = .stalled }
        await beat(1.5)

        // ---- 11.5 watching ----
        withAnimation(.uber(0.3)) { phase = .watching }
        selectionHaptic()
        await beat(0.6)
        withAnimation(.uber(0.25)) { callChip = true }
        await beat(2.5)
        withAnimation(.easeIn(duration: 0.2)) { callChip = false }
        await beat(1.9)

        // ---- 17.0 armed ----
        badgeScale = 0.8
        withAnimation(.uber(0.35)) { phase = .armed }
        await beat(0.4)
        withAnimation(.uber(0.2)) { badgeScale = 1 }
        // one calm pulse: 1 → 0.6 → 1 over 900ms
        await beat(0.3)
        withAnimation(.easeInOut(duration: 0.45 / Self.speed)) { pulseDim = true }
        await beat(0.45)
        withAnimation(.easeInOut(duration: 0.45 / Self.speed)) { pulseDim = false }
        await beat(3.85)

        // ---- 22.0 cancelledFlash — honesty beat, 0.9s ----
        withAnimation(.uber(0.25)) { phase = .cancelledFlash; cancelBanner = true }
        rigidHaptic()
        await beat(0.9)

        // ---- 22.9 PROMOTE — the hero, strictly serial ----
        // 1. cheap element leads: banner out first (anticipation)
        withAnimation(.easeIn(duration: 0.15)) { cancelBanner = false }
        await beat(0.15)
        // 2. the rise — matched geometry + map channels in the same frame
        withAnimation(.uber(0.45)) { phase = .promote }
        withAnimation(.uber(0.6).delay(0.1)) { backupDrawn = 1 }
        await beat(0.5)
        // 3. only after the row lands: header + label swap
        withAnimation(.uber(0.2)) { promoteSettled = true }
        await beat(0.25)
        // 4. ETA rolls last, with the success haptic
        withAnimation(.uber(0.3)) { displayedEta = 4 }
        successHaptic()
        await beat(0.6)

        // ---- 24.2 rescued ----
        withAnimation(.uber(0.3)) { phase = .rescued; cashShown = true }
        await beat(0.25)
        withAnimation(.uber(0.6)) { cashAmount = 25 }
        await beat(0.35)
        withAnimation(.uber(0.3)) { toastVisible = true }
        withAnimation(.linear(duration: 5.0 / Self.speed)) { backupProgress = 0.6 }
        await beat(3.0)
        withAnimation(.uber(0.25)) { toastVisible = false }
        await beat(2.0)

        // ---- 29.5 arriving ----
        withAnimation(.uber(0.35)) { phase = .arriving }
        withAnimation(.uber(0.3)) { displayedEta = 1 }
        withAnimation(.linear(duration: 2.6 / Self.speed)) { backupProgress = 1.0 }
        await beat(3.0)

        // ---- 32.5 endCard — the designed exit, the screenshot frame ----
        withAnimation(.uber(0.4)) { phase = .endCard }
        await beat(4.0)

        // ---- 36.5 fadeOut → loop ----
        withAnimation(.easeIn(duration: 0.4)) { fadeBlack = 1 }
        await beat(0.6)
    }

    // MARK: Haptics

    private func successHaptic() {
        #if canImport(UIKit)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        #endif
    }
    private func selectionHaptic() {
        #if canImport(UIKit)
        UISelectionFeedbackGenerator().selectionChanged()
        #endif
    }
    private func lightHaptic() {
        #if canImport(UIKit)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        #endif
    }
    private func rigidHaptic() {
        #if canImport(UIKit)
        UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
        #endif
    }
}

// MARK: - Matching sheet

struct MatchingSheet: View {
    var body: some View {
        VStack(spacing: 16) {
            Text("Confirming your Uber Go…")
                .font(uberFont(18, .bold))
                .foregroundStyle(.white)
            IndeterminateBar()
                .frame(height: 3)
                .padding(.horizontal, 16)
            Text("Cancel")
                .font(uberFont(14, .medium))
                .foregroundStyle(UberColor.textTertiary)
                .padding(.bottom, 18)
        }
        .padding(.top, 6)
        .frame(maxWidth: .infinity)
    }
}

struct IndeterminateBar: View {
    @State private var x: CGFloat = -0.4

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(UberColor.chip)
                Capsule()
                    .fill(.white)
                    .frame(width: geo.size.width * 0.35)
                    .offset(x: x * geo.size.width)
            }
        }
        .clipShape(Capsule())
        .onAppear {
            withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: false)) {
                x = 1.05
            }
        }
    }
}

// MARK: - Driver block

struct DriverBlock: View {
    let driver: Driver
    let showsShieldBadge: Bool

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            ZStack(alignment: .bottomTrailing) {
                Circle()
                    .fill(driver.photoTint)
                    .frame(width: 48, height: 48)
                    .overlay(
                        Text(driver.initials)
                            .font(uberFont(16, .medium))
                            .foregroundStyle(.white.opacity(0.9))
                    )
                if showsShieldBadge {
                    Image(systemName: "shield.fill")
                        .font(.system(size: 9))
                        .foregroundStyle(.white)
                        .frame(width: 18, height: 18)
                        .background(UberColor.blue, in: Circle())
                        .offset(x: 4, y: 2)
                } else {
                    Image(systemName: "car.fill")
                        .font(.system(size: 9))
                        .foregroundStyle(.black)
                        .frame(width: 18, height: 18)
                        .background(.white, in: Circle())
                        .offset(x: 4, y: 2)
                }
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(driver.name)
                    .font(uberFont(17, .medium))
                    .foregroundStyle(.white)
                HStack(spacing: 4) {
                    Image(systemName: "star.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(UberColor.textSecondary)
                    Text(driver.rating)
                        .font(uberFont(13, .medium))
                        .foregroundStyle(UberColor.textSecondary)
                }
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 4) {
                Text(driver.plate)
                    .font(uberFont(15, .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(UberColor.chip, in: RoundedRectangle(cornerRadius: 6))
                    .id(driver.plate)
                    .transition(.push(from: .bottom).animation(.uber(0.15).delay(0.2)))
                Text(driver.vehicle)
                    .font(uberFont(12))
                    .foregroundStyle(UberColor.textSecondary)
                    .lineLimit(1)
                    .id("vehicle-\(driver.id)")
                    .transition(.opacity.animation(.uber(0.15).delay(0.2)))
            }
        }
        .clipped()
    }
}

// MARK: - Confidence row

struct ConfidenceRow: View {
    let phase: Phase
    let confidence: Confidence
    let pulseDim: Bool
    let promoteSettled: Bool

    private var shieldLabel: Bool {
        switch phase {
        case .promote, .rescued: promoteSettled
        case .arriving: true
        default: false
        }
    }

    private var label: String {
        if shieldLabel { return "Shield activated ✓" }
        switch confidence {
        case .high: return "Pickup confidence · High ✓"
        case .medium: return "Pickup confidence · Medium"
        case .low: return "Pickup confidence · Low"
        }
    }

    private var subline: String? {
        switch phase {
        case .watching: "Driver hasn’t moved · We’re watching this"
        case .armed: "Hmm, Ramesh seems busy. We’re holding Suresh nearby, just in case 🤝"
        default: nil
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 12) {
                HStack(spacing: 3) {
                    ForEach(0..<3, id: \.self) { i in
                        Capsule()
                            .fill(i < confidence.rawValue ? confidence.color : UberColor.chip)
                            .frame(height: 4)
                            .opacity((confidence == .low && i == 0 && pulseDim) ? 0.6 : 1)
                    }
                }
                .frame(width: 96)
                .animation(.uber(0.3), value: confidence)

                Text(label)
                    .font(uberFont(13, .medium))
                    .foregroundStyle(shieldLabel ? UberColor.green : UberColor.textSecondary)
                    .id(label)
                    .transition(.opacity.animation(.uber(0.15)))
                Spacer()
            }

            if let subline {
                Text(subline)
                    .font(uberFont(13))
                    .foregroundStyle(UberColor.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
                    .id(subline)
                    .transition(.opacity.animation(.uber(0.2)))
            }
        }
        .animation(.uber(0.3), value: phase)
    }
}

// MARK: - Shield row (pre-promotion home of the backup)

struct ShieldRow: View {
    let badgeScale: CGFloat
    let namespace: Namespace.ID

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 12) {
                ZStack(alignment: .bottomTrailing) {
                    Circle()
                        .fill(suresh.photoTint)
                        .frame(width: 40, height: 40)
                        .overlay(
                            Text(suresh.initials)
                                .font(uberFont(13, .medium))
                                .foregroundStyle(.white.opacity(0.9))
                        )
                    Image(systemName: "shield.fill")
                        .font(.system(size: 9))
                        .foregroundStyle(.white)
                        .frame(width: 16, height: 16)
                        .background(UberColor.blue, in: Circle())
                        .scaleEffect(badgeScale)
                        .offset(x: 3, y: 2)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text("Backup ready 🤝")
                        .font(uberFont(15, .medium))
                        .foregroundStyle(.white)
                    Text("Suresh (4.8★, Swift Dzire) is 4 mins away. If this trip falls through, you’re covered. No action needed.")
                        .font(uberFont(13))
                        .foregroundStyle(UberColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Text("4 min")
                    .font(uberFont(15, .medium))
                    .foregroundStyle(.white)
            }
            Text("Suresh is held for 5 min. Released the moment Ramesh moves.")
                .font(uberFont(12))
                .foregroundStyle(UberColor.textTertiary)
        }
        .padding(14)
        .background(UberColor.card, in: RoundedRectangle(cornerRadius: 12))
        .matchedGeometryEffect(id: "promote", in: namespace)
    }
}

// MARK: - End card (the designed exit)

struct EndCard: View {
    @State private var glyphScale: CGFloat = 0.9

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "shield.checkered")
                .font(.system(size: 52, weight: .medium))
                .foregroundStyle(UberColor.blue)
                .scaleEffect(glyphScale)
                .padding(.top, 22)
            Text("You never even felt it.")
                .font(uberFont(28, .bold))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
            VStack(spacing: 8) {
                Text("Ramesh cancelled · Suresh had you covered")
                    .font(uberFont(14, .medium))
                    .foregroundStyle(UberColor.textSecondary)
                Text("0 min lost · ₹25 Uber Cash added")
                    .font(uberFont(14, .medium))
                    .foregroundStyle(UberColor.green)
            }
            HStack(spacing: 6) {
                Image(systemName: "shield.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(UberColor.textTertiary)
                Text("Cancel Shield · Uber")
                    .font(uberFont(12, .medium))
                    .foregroundStyle(UberColor.textTertiary)
            }
            .padding(.top, 6)
            .padding(.bottom, 30)
        }
        .frame(maxWidth: .infinity)
        .onAppear {
            withAnimation(.uber(0.45).delay(0.15)) { glyphScale = 1 }
        }
        .onDisappear { glyphScale = 0.9 }
    }
}

// MARK: - Map

struct MapLayer: View {
    let phase: Phase
    let routeDrawn: CGFloat
    let routeProgress: CGFloat
    let backupDrawn: CGFloat
    let backupProgress: CGFloat
    let callChip: Bool
    let reduceMotion: Bool

    private var primaryGone: Bool { phase >= .cancelledFlash }
    private var backupHeld: Bool { phase == .armed || phase == .cancelledFlash }
    private var backupActive: Bool { phase >= .promote }

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            ZStack {
                MapCanvas()

                // Primary route — consumed behind the car, dissolves on cancellation
                PolylineShape(points: primaryRoute)
                    .trim(from: routeProgress, to: routeDrawn)
                    .stroke(.white, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
                    .opacity(primaryGone ? 0 : 1)
                    .animation(.easeIn(duration: 0.25), value: primaryGone)

                // Backup route — draws on at promote
                PolylineShape(points: backupRoute)
                    .trim(from: backupProgress, to: backupDrawn)
                    .stroke(.white, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
                    .opacity(backupActive ? 1 : 0)
                    .animation(.uber(0.3), value: backupActive)

                // Radar rings while matching
                if phase == .matching {
                    RadarRings(reduceMotion: reduceMotion)
                        .position(x: pickupPoint.x * size.width, y: pickupPoint.y * size.height)
                        .transition(.opacity)
                }

                // Pickup pin
                if phase != .matching {
                    pickupPin
                        .position(x: pickupPoint.x * size.width, y: pickupPoint.y * size.height - 26)
                        .transition(.opacity.combined(with: .scale(scale: 0.9)))
                }

                // Ramesh's car — drives, stalls, pulses idle, dissolves on cancel
                if phase >= .assigned {
                    ZStack {
                        if phase == .watching || phase == .stalled {
                            IdlePulseRing(active: phase == .watching, reduceMotion: reduceMotion)
                        }
                        CarMarker(dimmed: false)
                    }
                    .modifier(AlongPath(progress: routeProgress, points: primaryRoute, size: size, rotates: false))
                    .opacity(primaryGone ? 0 : 1)
                    .animation(.easeIn(duration: 0.25), value: primaryGone)
                    .transition(.opacity.combined(with: .scale(scale: 0.8)))
                }

                // "Ramesh called you" chip near the stalled car
                if callChip {
                    let stallPoint = polylinePoint(primaryRoute, at: 0.4).point
                    HStack(spacing: 6) {
                        Text("📞").font(.system(size: 11))
                        Text("Ramesh called you")
                            .font(uberFont(12, .medium))
                            .foregroundStyle(.white)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(Color.black, in: Capsule())
                    .position(x: stallPoint.x * size.width + 8, y: stallPoint.y * size.height - 34)
                    .transition(.opacity.combined(with: .scale(scale: 0.92, anchor: .bottom)))
                }

                // Suresh's car — held at 40% in a dashed circle, then promoted
                if backupHeld || backupActive {
                    ZStack {
                        Circle()
                            .stroke(style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                            .foregroundStyle(.white.opacity(0.7))
                            .frame(width: 64, height: 64)
                            .scaleEffect(backupActive ? 1.6 : 1)
                            .opacity(backupActive ? 0 : 1)
                            .animation(.uber(0.4), value: backupActive)
                        CarMarker(dimmed: !backupActive)
                            .animation(.uber(0.3), value: backupActive)
                    }
                    .modifier(AlongPath(progress: backupProgress, points: backupRoute, size: size, rotates: false))
                    .transition(.opacity)
                }

                mapLabel("LALGHATI", "लालघाटी").position(x: size.width * 0.3, y: size.height * 0.33)
                mapLabel("ABBAS NAGAR", "अब्बास नगर").position(x: size.width * 0.72, y: size.height * 0.12)
            }
            .animation(.uber(0.35), value: phase)
        }
    }

    private var pickupPin: some View {
        VStack(spacing: 0) {
            Text("Pickup spot")
                .font(uberFont(13, .medium))
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color.black)
            Rectangle()
                .fill(Color.black)
                .frame(width: 2, height: 10)
            RoundedRectangle(cornerRadius: 2)
                .fill(.white)
                .frame(width: 10, height: 10)
                .overlay(RoundedRectangle(cornerRadius: 2).stroke(Color.black, lineWidth: 3))
        }
    }

    private func mapLabel(_ en: String, _ hi: String) -> some View {
        VStack(spacing: 1) {
            Text(en).font(uberFont(11, .medium)).kerning(1.2)
            Text(hi).font(.system(size: 10))
        }
        .foregroundStyle(Color(hex: 0x6B7683))
    }
}

struct CarMarker: View {
    let dimmed: Bool

    var body: some View {
        Image(systemName: "car.fill")
            .font(.system(size: 14, weight: .bold))
            .foregroundStyle(.black)
            .frame(width: 32, height: 32)
            .background(.white, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(.black, lineWidth: 2))
            .opacity(dimmed ? 0.4 : 1)
    }
}

/// Slow expanding rings on the stalled car — "he isn't moving".
struct IdlePulseRing: View {
    let active: Bool
    let reduceMotion: Bool
    @State private var expand = false

    var body: some View {
        Circle()
            .stroke(Color(hex: 0x9AA3AD).opacity(expand ? 0 : 0.5), lineWidth: 2)
            .frame(width: 32, height: 32)
            .scaleEffect(expand ? 2.2 : 1)
            .onAppear {
                guard active, !reduceMotion else { return }
                withAnimation(.easeOut(duration: 1.2).repeatForever(autoreverses: false)) {
                    expand = true
                }
            }
    }
}

/// Expanding radar rings at the pickup while matching.
struct RadarRings: View {
    let reduceMotion: Bool

    var body: some View {
        ZStack {
            if reduceMotion {
                Circle().stroke(.white.opacity(0.3), lineWidth: 1.5).frame(width: 90, height: 90)
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { tl in
                    let t = tl.date.timeIntervalSinceReferenceDate
                    ZStack {
                        ForEach(0..<3, id: \.self) { i in
                            let p = CGFloat((t / 2.0 + Double(i) / 3.0).truncatingRemainder(dividingBy: 1))
                            Circle()
                                .stroke(.white.opacity(Double(1 - p) * 0.45), lineWidth: 1.5)
                                .frame(width: 30 + p * 130, height: 30 + p * 130)
                        }
                    }
                }
            }
            Circle().fill(.white).frame(width: 10, height: 10)
        }
    }
}

/// Hand-drawn dark map: blocks + two road weights, Uber's Google-dark palette.
struct MapCanvas: View {
    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(UberColor.mapBG))

            var water = Path()
            water.move(to: CGPoint(x: 0, y: h * 0.55))
            water.addCurve(
                to: CGPoint(x: w * 0.3, y: h * 0.78),
                control1: CGPoint(x: w * 0.15, y: h * 0.55),
                control2: CGPoint(x: w * 0.28, y: h * 0.62)
            )
            water.addLine(to: CGPoint(x: 0, y: h * 0.9))
            water.closeSubpath()
            ctx.fill(water, with: .color(UberColor.mapWater))

            let blocks: [CGRect] = [
                CGRect(x: 0.05, y: 0.05, width: 0.16, height: 0.08),
                CGRect(x: 0.30, y: 0.04, width: 0.20, height: 0.10),
                CGRect(x: 0.60, y: 0.05, width: 0.18, height: 0.12),
                CGRect(x: 0.84, y: 0.08, width: 0.14, height: 0.10),
                CGRect(x: 0.06, y: 0.20, width: 0.14, height: 0.10),
                CGRect(x: 0.44, y: 0.20, width: 0.18, height: 0.10),
                CGRect(x: 0.66, y: 0.18, width: 0.10, height: 0.09),
                CGRect(x: 0.82, y: 0.22, width: 0.16, height: 0.10),
                CGRect(x: 0.30, y: 0.38, width: 0.20, height: 0.08),
                CGRect(x: 0.62, y: 0.42, width: 0.22, height: 0.10),
                CGRect(x: 0.40, y: 0.52, width: 0.24, height: 0.09),
                CGRect(x: 0.70, y: 0.56, width: 0.20, height: 0.10),
            ]
            for b in blocks {
                let r = CGRect(x: b.minX * w, y: b.minY * h, width: b.width * w, height: b.height * h)
                ctx.fill(Path(roundedRect: r, cornerRadius: 3), with: .color(UberColor.mapBlock))
            }

            let major: [(CGPoint, CGPoint)] = [
                (CGPoint(x: 0.26, y: 0), CGPoint(x: 0.26, y: 1)),
                (CGPoint(x: 0.56, y: 0), CGPoint(x: 0.56, y: 1)),
                (CGPoint(x: 0, y: 0.34), CGPoint(x: 1, y: 0.34)),
                (CGPoint(x: 0, y: 0.17), CGPoint(x: 1, y: 0.17)),
            ]
            for (a, b) in major {
                var p = Path()
                p.move(to: CGPoint(x: a.x * w, y: a.y * h))
                p.addLine(to: CGPoint(x: b.x * w, y: b.y * h))
                ctx.stroke(p, with: .color(UberColor.mapRoad), lineWidth: 7)
            }

            let minor: [(CGPoint, CGPoint)] = [
                (CGPoint(x: 0.40, y: 0), CGPoint(x: 0.40, y: 0.6)),
                (CGPoint(x: 0.70, y: 0.1), CGPoint(x: 0.70, y: 0.7)),
                (CGPoint(x: 0.88, y: 0), CGPoint(x: 0.88, y: 0.55)),
                (CGPoint(x: 0, y: 0.50), CGPoint(x: 1, y: 0.50)),
                (CGPoint(x: 0.2, y: 0.66), CGPoint(x: 1, y: 0.66)),
                (CGPoint(x: 0.1, y: 0.07), CGPoint(x: 0.85, y: 0.07)),
            ]
            for (a, b) in minor {
                var p = Path()
                p.move(to: CGPoint(x: a.x * w, y: a.y * h))
                p.addLine(to: CGPoint(x: b.x * w, y: b.y * h))
                ctx.stroke(p, with: .color(UberColor.mapRoad), lineWidth: 3)
            }
        }
    }
}

// MARK: - Toast

struct TopToast: View {
    let visible: Bool

    var body: some View {
        VStack {
            HStack(spacing: 8) {
                Image(systemName: "shield.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(UberColor.blue)
                Text("Switched to Suresh · You never even felt it.")
                    .font(uberFont(14, .medium))
                    .foregroundStyle(.white)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(Color.black, in: Capsule())
            .shadow(color: .black.opacity(0.4), radius: 12, y: 4)
            .offset(y: visible ? 0 : -120)
            Spacer()
        }
        .padding(.top, 8)
    }
}

// MARK: - Preview

#Preview("Cancel Shield — film") {
    ContentView()
}

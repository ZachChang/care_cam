import SwiftUI

/// Bed-zone configuration. The zone is stored in normalized 0...1 coordinates so
/// it stays valid regardless of camera resolution.
///
/// Drag anywhere on the live preview to draw the bed zone — the same aspect-fill
/// transform used to render the preview maps the gesture back to normalized
/// space, so what you draw is what the pose pipeline evaluates against.
struct ZoneSetupView: View {
    @EnvironmentObject private var camera: CameraSessionController
    @State private var zone: NormalizedRect = BedZoneStore.load()
    @State private var dragStart: CGPoint?
    @State private var showSavedConfirmation = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                drawingSurface
                valuesRow
                buttons
                Spacer()
            }
            .padding()
            .navigationTitle("Zone Setup")
            .onAppear {
                zone = BedZoneStore.load()
                camera.requestAccess { _ in }
                camera.startPreview()
            }
            .onDisappear { camera.stopPreview() }
            .alert("Bed zone saved", isPresented: $showSavedConfirmation) {
                Button("OK", role: .cancel) {}
            }
        }
    }

    private var drawingSurface: some View {
        GeometryReader { geo in
            let transform = AspectFillTransform(viewSize: geo.size, imageAspect: camera.orientedAspect)
            let zoneRect = transform.rect(zone.clamped())

            ZStack {
                if camera.isAuthorized {
                    CameraPreview(session: camera.session)
                } else {
                    Rectangle()
                        .fill(Color(.secondarySystemBackground))
                        .overlay(
                            Text("Camera unavailable — drag to set the zone")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        )
                }

                Rectangle()
                    .strokeBorder(Color.accentColor, lineWidth: 3)
                    .background(Color.accentColor.opacity(0.15))
                    .frame(width: max(zoneRect.width, 0), height: max(zoneRect.height, 0))
                    .position(x: zoneRect.midX, y: zoneRect.midY)
                    .allowsHitTesting(false)
            }
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        if dragStart == nil { dragStart = value.startLocation }
                        let a = transform.normalized(dragStart ?? value.startLocation)
                        let b = transform.normalized(value.location)
                        zone = rect(from: a, to: b)
                    }
                    .onEnded { _ in dragStart = nil }
            )
        }
        .frame(height: 360)
    }

    private var valuesRow: some View {
        HStack {
            valueLabel("X", zone.x)
            valueLabel("Y", zone.y)
            valueLabel("W", zone.width)
            valueLabel("H", zone.height)
        }
        .padding()
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
    }

    private func valueLabel(_ title: String, _ value: Double) -> some View {
        VStack(spacing: 2) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value, format: .number.precision(.fractionLength(2)))
                .font(.callout.monospacedDigit())
        }
        .frame(maxWidth: .infinity)
    }

    private var buttons: some View {
        HStack(spacing: 12) {
            Button {
                BedZoneStore.reset()
                zone = BedZoneStore.load()
            } label: {
                Label("Reset", systemImage: "arrow.counterclockwise")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)

            Button {
                BedZoneStore.save(zone)
                zone = BedZoneStore.load()
                showSavedConfirmation = true
            } label: {
                Label("Save Zone", systemImage: "square.and.arrow.down")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
        }
    }

    private func rect(from a: CGPoint, to b: CGPoint) -> NormalizedRect {
        NormalizedRect(
            x: min(a.x, b.x),
            y: min(a.y, b.y),
            width: abs(a.x - b.x),
            height: abs(a.y - b.y)
        ).clamped()
    }
}

#Preview {
    ZoneSetupView()
        .environmentObject(CameraSessionController())
}

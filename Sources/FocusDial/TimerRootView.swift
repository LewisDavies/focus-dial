import SwiftUI

/// Places the square dial at the top and, on demand, a label caption that
/// slightly overlaps the dial's bottom rim. Owns the label editing UI state and
/// asks the controller to resize the window when the caption shows or hides.
struct TimerRootView: View {
    @ObservedObject var model: TimerViewModel
    @State private var isEditing = false
    @State private var hovering = false
    /// After clearing a label the cursor is still over the dial; suppress the pen
    /// until the mouse leaves and returns so it doesn't pop straight back.
    @State private var penSuppressed = false
    @FocusState private var fieldFocused: Bool

    private var showsCaption: Bool { isEditing || !model.label.isEmpty }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let ch = w * 0.15 // caption capsule height

            ZStack {
                ClockFaceView(model: model)
                    .frame(width: w, height: w)
                    .position(x: w / 2, y: w / 2) // pinned to the top square

                let showPen = hovering && !isEditing && model.label.isEmpty && !penSuppressed
                penButton(w: w)
                    .position(x: w * 0.84, y: w * 0.84)
                    .opacity(showPen ? 1 : 0)
                    .allowsHitTesting(showPen)
                    .animation(.easeInOut(duration: 0.2), value: showPen)

                // Always laid out and anchored; only its opacity animates, so it
                // fades in place with no movement (a .transition on a positioned
                // view animates it in/out from its layout spot).
                caption(w: w, ch: ch)
                    .position(x: w / 2, y: w * 0.97) // straddles the dial's bottom rim
                    .opacity(showsCaption ? 1 : 0)
                    .allowsHitTesting(showsCaption)
            }
            .frame(width: w, height: geo.size.height)
            .contentShape(Rectangle())
            .onHover { inside in
                hovering = inside
                if !inside { penSuppressed = false } // reset once the cursor leaves
            }
            .animation(.easeInOut(duration: 0.2), value: showsCaption)
            .onChange(of: showsCaption) { _, visible in model.onWantsCaption?(visible) }
            .onChange(of: isEditing) { _, editing in
                if editing { model.onBeginEdit?() } else { model.commitLabel() }
            }
            .onChange(of: fieldFocused) { _, focused in if !focused && isEditing { isEditing = false } }
            .onChange(of: model.endEditingTick) { _, _ in if isEditing { isEditing = false } }
        }
    }

    private func penButton(w: CGFloat) -> some View {
        Button {
            isEditing = true
        } label: {
            Image(systemName: "pencil")
                .font(.system(size: max(13, w * 0.075), weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: max(28, w * 0.16), height: max(28, w * 0.16))
                .background(.regularMaterial, in: Circle())
                .overlay(Circle().strokeBorder(.black.opacity(0.06)))
        }
        .buttonStyle(.plain)
        .help("Add a label")
    }

    @ViewBuilder
    private func caption(w: CGFloat, ch: CGFloat) -> some View {
        // Fixed inner width so the capsule never resizes with the label length.
        let contentWidth = w * 0.62
        Group {
            if isEditing {
                TextField("Add a label", text: $model.label)
                    .textFieldStyle(.plain)
                    .multilineTextAlignment(.center)
                    .focused($fieldFocused)
                    .onSubmit { isEditing = false }
                    .onAppear {
                        // Defer a beat so the field is installed in the (now key)
                        // window before we claim focus, otherwise it doesn't stick.
                        Task { @MainActor in
                            try? await Task.sleep(for: .milliseconds(80))
                            fieldFocused = true
                        }
                    }
            } else {
                Text(model.label)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    // Fade the trailing edge under the ✕ on hover (gradient mask),
                    // so the text isn't abruptly clipped.
                    .mask(
                        LinearGradient(
                            stops: [
                                .init(color: .black, location: 0),
                                .init(color: .black, location: 0.72),
                                .init(color: .black.opacity(hovering ? 0 : 1), location: 1.0),
                            ],
                            startPoint: .leading, endPoint: .trailing)
                    )
                    .overlay(alignment: .trailing) {
                        Button {
                            penSuppressed = true
                            model.label = ""
                            model.commitLabel()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: max(10, w * 0.065), weight: .semibold))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .opacity(hovering ? 1 : 0)
                        .allowsHitTesting(hovering)
                        .help("Remove label")
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { isEditing = true }
                    .animation(.easeInOut(duration: 0.15), value: hovering)
            }
        }
        .font(.system(size: max(11, w * 0.09), weight: .medium))
        .foregroundStyle(.primary)
        .frame(width: contentWidth, height: ch)
        .padding(.horizontal, w * 0.07)
        .background(.regularMaterial, in: Capsule())
    }
}

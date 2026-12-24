import SwiftUI
import PhotosUI

struct EditorScreen: View {
    @EnvironmentObject private var settings: SettingsStore
    let shot: CapturedShot

    @State private var editSettings = EditSettings()
    @State private var selectedTab: EditorTab = .looks
    @State private var selectedLook: FilmLook = .original
    @State private var undoStack: [EditSettings] = []
    @State private var redoStack: [EditSettings] = []
    @State private var isSaving = false
    @State private var showDeleteConfirm = false
    @State private var toast: String?

    enum EditorTab: String, CaseIterable {
        case looks = "Looks"
        case adjust = "Adjust"
        case effects = "Effects"
        case frames = "Frames"
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 0) {
                // Preview area with white frame
                ZStack {
                    Color.gray.opacity(0.3)
                    Image(uiImage: shot.framedImage)
                        .resizable()
                        .scaledToFit()
                        .padding(20)
                        .background(Color.white)
                        .shadow(color: .black.opacity(0.3), radius: 10)
                }
                .frame(maxHeight: .infinity)

                // Tabs
                HStack(spacing: 0) {
                    ForEach(EditorTab.allCases, id: \.self) { tab in
                        Button {
                            selectedTab = tab
                        } label: {
                            Text(tab.rawValue)
                                .font(Theme.rounded(13, weight: .bold))
                                .foregroundStyle(selectedTab == tab ? Theme.yellow : .white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .background(Color.black.opacity(0.8))

                // Tab content
                Group {
                    switch selectedTab {
                    case .looks:
                        LooksPanel(selectedLook: $selectedLook, editSettings: $editSettings)
                    case .adjust:
                        AdjustPanel(editSettings: $editSettings)
                    case .effects:
                        EffectsPanel(editSettings: $editSettings)
                    case .frames:
                        FramesPanel(editSettings: $editSettings)
                    }
                }
                .frame(height: 120)
                .background(Color.black.opacity(0.9))

                // Bottom action bar
                HStack(spacing: 12) {
                    Button {
                        showDeleteConfirm = true
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(.red)
                            .frame(width: 44, height: 44)
                            .glass(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Delete")

                    Spacer()

                    Button {
                        undo()
                    } label: {
                        Image(systemName: "arrow.uturn.backward")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 44, height: 44)
                            .glass(Circle())
                    }
                    .buttonStyle(.plain)
                    .disabled(undoStack.isEmpty)
                    .accessibilityLabel("Undo")

                    Button {
                        redo()
                    } label: {
                        Image(systemName: "arrow.uturn.forward")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 44, height: 44)
                            .glass(Circle())
                    }
                    .buttonStyle(.plain)
                    .disabled(redoStack.isEmpty)
                    .accessibilityLabel("Redo")

                    Spacer()

                    Button {
                        saveOriginal()
                    } label: {
                        Text("Save Original")
                            .font(Theme.rounded(13, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .glassCapsule()
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Save Original")

                    Button {
                        save()
                    } label: {
                        Text("Save")
                            .font(Theme.rounded(15, weight: .heavy))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 24)
                            .padding(.vertical, 10)
                            .background(Capsule().fill(Theme.yellow))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Save")
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(Color.black)
            }
        }
        .onChange(of: editSettings) { oldValue, newValue in
            undoStack.append(oldValue)
            redoStack.removeAll()
        }
        .alert("Delete this photo?", isPresented: $showDeleteConfirm) {
            Button("Delete", role: .destructive) {
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        }
        .overlay(alignment: .top) {
            if let toast {
                Text(toast)
                    .font(Theme.rounded(13, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .glassCapsule()
                    .padding(.top, 60)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
    }

    private func undo() {
        guard let last = undoStack.popLast() else { return }
        redoStack.append(editSettings)
        editSettings = last
    }

    private func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(editSettings)
        editSettings = next
    }

    private func save() {
        isSaving = true
        // Save edited image
        showToast("Saved")
        isSaving = false
    }

    private func saveOriginal() {
        showToast("Original saved")
    }

    private func dismiss() {
        // Dismiss editor
    }
}

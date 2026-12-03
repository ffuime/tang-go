import SwiftUI
import PhotosUI

// MARK: - Scame のトップ（スキャン一覧）

private struct PendingPages: Identifiable {
    let id = UUID()
    let images: [UIImage]
}

struct ScameHomeView: View {
    @State private var items: [ScanItem] = []
    @State private var showCamera = false
    @State private var showPicker = false
    @State private var picked: [PhotosPickerItem] = []
    @State private var captured: UIImage?
    @State private var pending: PendingPages?
    @State private var selecting = false
    /// 選んだ順がつなげる順になる
    @State private var selection: [ScanItem] = []
    @State private var viewing: ScanItem?
    @State private var confirmDelete = false
    @State private var working = false
    @State private var message: String?

    private let columns = [GridItem(.adaptive(minimum: 105), spacing: 12)]

    var body: some View {
        NavigationStack {
            ScrollView {
                if items.isEmpty {
                    ContentUnavailableView("スキャンはまだありません", systemImage: "doc.viewfinder",
                                           description: Text("下のボタンから、撮影するか写真を選んでください。"))
                        .padding(.top, 100)
                } else {
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(items) { item in
                            cell(item)
                        }
                    }
                    .padding(16)
                }
            }
            .contentMargins(.bottom, 100, for: .scrollContent)
            .background(Color(.systemGroupedBackground))
            .sidebarRoot(.scame)
            .navigationTitle(selecting ? "\(selection.count)枚を選択" : "Scame")
            .toolbar { toolbarContent }
            .overlay(alignment: .bottom) { bottomBar }
            .overlay {
                if working {
                    ProgressView()
                        .padding(24)
                        .glassRounded()
                }
            }
            .photosPicker(isPresented: $showPicker, selection: $picked, maxSelectionCount: 20, matching: .images)
            .onChange(of: picked) { _, new in
                if !new.isEmpty { load(new) }
            }
            .fullScreenCover(isPresented: $showCamera, onDismiss: {
                if let image = captured {
                    captured = nil
                    pending = PendingPages(images: [image])
                }
            }) {
                CameraPicker { captured = $0 }
                    .ignoresSafeArea()
            }
            .fullScreenCover(item: $pending, onDismiss: reload) { p in
                ScameEditFlow(images: p.images)
            }
            .sheet(item: $viewing) { item in
                ScanDetailView(item: item) { reload() }
            }
            .confirmationDialog("\(selection.count)枚を削除しますか？", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("削除", role: .destructive) {
                    for item in selection { ScameStore.delete(item) }
                    endSelecting()
                    reload()
                }
            }
            .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("OK", role: .cancel) {}
            }
            .onAppear(perform: reload)
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            SidebarButton()
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button {
                if selecting { endSelecting() } else { selecting = true }
            } label: {
                Image(systemName: selecting ? "xmark" : "checkmark.circle")
            }
            .accessibilityLabel(selecting ? "選択をやめる" : "選択")
            .disabled(items.isEmpty)
        }
    }

    @ViewBuilder
    private var bottomBar: some View {
        if selecting {
            HStack(spacing: 14) {
                Button {
                    join()
                } label: {
                    Label("つなげて写真に保存", systemImage: "rectangle.portrait.on.rectangle.portrait.fill")
                        .font(.headline)
                }
                .primaryButton()
                .disabled(selection.isEmpty || working)
                Button(role: .destructive) {
                    confirmDelete = true
                } label: {
                    Image(systemName: "trash.fill")
                }
                .secondaryButton()
                .disabled(selection.isEmpty)
            }
            .controlSize(.large)
            .padding(.bottom, 12)
        } else {
            HStack {
                FloatingActionButton(systemImage: "photo.fill", tint: .orange, label: "写真を選ぶ") {
                    showPicker = true
                }
                Spacer()
                if CameraPicker.isAvailable {
                    FloatingActionButton(systemImage: "camera.fill", tint: .appAccent, label: "撮影する") {
                        showCamera = true
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 12)
        }
    }

    private func cell(_ item: ScanItem) -> some View {
        let order = selection.firstIndex(of: item)
        return Button {
            if selecting {
                if let order { selection.remove(at: order) } else { selection.append(item) }
            } else {
                viewing = item
            }
        } label: {
            ScanThumbnail(item: item)
                .overlay(alignment: .topTrailing) {
                    if selecting {
                        Text(order.map { "\($0 + 1)" } ?? "")
                            .font(.footnote.bold())
                            .foregroundStyle(.white)
                            .frame(width: 26, height: 26)
                            .background(order == nil ? Color.black.opacity(0.25) : Color.appAccent, in: Circle())
                            .overlay(Circle().stroke(.white, lineWidth: 2))
                            .padding(6)
                    }
                }
        }
        .buttonStyle(.plain)
    }

    private func reload() {
        items = ScameStore.items()
    }

    private func endSelecting() {
        selecting = false
        selection = []
    }

    private func load(_ new: [PhotosPickerItem]) {
        working = true
        Task {
            var images: [UIImage] = []
            for item in new {
                if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                    images.append(image.normalized(maxSide: 3000))
                }
            }
            picked = []
            working = false
            if images.isEmpty {
                message = "写真を読み込めませんでした"
            } else {
                pending = PendingPages(images: images)
            }
        }
    }

    private func join() {
        working = true
        let urls = selection.map(\.url)
        Task {
            let result = await Task.detached(priority: .userInitiated) { () -> UIImage? in
                let images = urls.compactMap { UIImage(contentsOfFile: $0.path) }
                return ScameStore.joined(images)
            }.value
            var ok = false
            if let result { ok = await ScameStore.saveToPhotos(result) }
            working = false
            message = ok ? "写真アプリに保存しました" : "保存できませんでした。設定で写真への追加を許可してください"
            if ok { endSelecting() }
        }
    }
}

private struct ScanThumbnail: View {
    let item: ScanItem
    @State private var image: UIImage?

    var body: some View {
        Color(.secondarySystemGroupedBackground)
            .aspectRatio(3.0 / 4.0, contentMode: .fit)
            .overlay {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .task(id: item.id) { image = ScameStore.thumbnail(item) }
    }
}

private struct ScanDetailView: View {
    let item: ScanItem
    let onDelete: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var message: String?
    @State private var confirmDelete = false

    var body: some View {
        NavigationStack {
            ScrollView {
                if let image = UIImage(contentsOfFile: item.url.path) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .padding(12)
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    CancelToolbarButton { dismiss() }
                }
                ToolbarItemGroup(placement: .primaryAction) {
                    ShareLink(item: item.url)
                    Button {
                        save()
                    } label: {
                        Image(systemName: "square.and.arrow.down.fill")
                    }
                    .accessibilityLabel("写真に保存")
                    Button(role: .destructive) {
                        confirmDelete = true
                    } label: {
                        Image(systemName: "trash.fill")
                    }
                    .accessibilityLabel("削除")
                }
            }
            .confirmationDialog("このスキャンを削除しますか？", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("削除", role: .destructive) {
                    ScameStore.delete(item)
                    onDelete()
                    dismiss()
                }
            }
            .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("OK", role: .cancel) {}
            }
        }
    }

    private func save() {
        guard let image = UIImage(contentsOfFile: item.url.path) else { return }
        Task {
            let ok = await ScameStore.saveToPhotos(image)
            message = ok ? "写真アプリに保存しました" : "保存できませんでした。設定で写真への追加を許可してください"
        }
    }
}

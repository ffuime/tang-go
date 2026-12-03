import SwiftUI

// MARK: - 1枚ずつ「範囲」→「仕上げ」

struct ScameEditFlow: View {
    let images: [UIImage]
    @Environment(\.dismiss) private var dismiss
    @State private var index = 0
    @State private var source: UIImage?
    @State private var shape = PageShape.full
    @State private var prepared: PagePrepared?
    @State private var working = false

    var body: some View {
        NavigationStack {
            Group {
                if let prepared {
                    CleanView(prepared: prepared, onBack: { self.prepared = nil }, onSave: save)
                } else if let source {
                    CornerView(image: source, shape: $shape, onNext: crop)
                } else {
                    ProgressView()
                }
            }
            .navigationTitle("\(index + 1) / \(images.count)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    CancelToolbarButton { dismiss() }
                }
            }
            .overlay {
                if working {
                    ProgressView("処理中")
                        .padding(24)
                        .glassRounded()
                }
            }
            .disabled(working)
        }
        .task(id: index) { await prepare() }
    }

    private func prepare() async {
        source = nil
        prepared = nil
        let input = images[index]
        let result = await Task.detached(priority: .userInitiated) { () -> (UIImage, PageShape) in
            let image = input.normalized(maxSide: 3000)
            return (image, PageDetector.detect(image) ?? PageShape.full)
        }.value
        shape = result.1
        source = result.0
    }

    private func crop() {
        guard let source else { return }
        let current = shape
        working = true
        Task {
            let result = await Task.detached(priority: .userInitiated) { () -> PagePrepared? in
                guard let pixels = PixelImage(source) else { return nil }
                return PagePrepared(PageWarper.warp(pixels, shape: current))
            }.value
            prepared = result
            working = false
        }
    }

    private func save(_ image: UIImage) {
        ScameStore.add(image)
        if index + 1 < images.count {
            prepared = nil
            index += 1
        } else {
            dismiss()
        }
    }
}

// MARK: - 範囲の調整

private struct CornerView: View {
    let image: UIImage
    @Binding var shape: PageShape
    let onNext: () -> Void
    @State private var showBends = false
    @State private var dragStart: CGPoint?

    var body: some View {
        VStack(spacing: 12) {
            GeometryReader { geo in
                let frame = fitted(in: geo.size)
                ZStack {
                    Image(uiImage: image)
                        .resizable()
                        .frame(width: frame.width, height: frame.height)
                        .position(x: frame.midX, y: frame.midY)
                    outline(frame)
                        .stroke(Color.appAccent, lineWidth: 2)
                    ForEach(0..<4, id: \.self) { i in
                        handle(at: screen(shape.corners[i], frame), size: 22) { moved in
                            shape.corners[i] = moved
                        } start: {
                            shape.corners[i]
                        } frame: {
                            frame
                        }
                    }
                    if showBends {
                        ForEach(0..<4, id: \.self) { i in
                            handle(at: screen(middle(i), frame), size: 16) { moved in
                                let base = straightMiddle(i)
                                shape.bends[i] = CGSize(width: moved.x - base.x, height: moved.y - base.y)
                            } start: {
                                middle(i)
                            } frame: {
                                frame
                            }
                        }
                    }
                }
            }
            .padding(16)

            Toggle("曲がり・折れを直す（辺の中央も動かす）", isOn: $showBends)
                .font(.subheadline)
                .padding(.horizontal, 20)
            HStack(spacing: 14) {
                Button {
                    shape = PageDetector.detect(image) ?? PageShape.full
                } label: {
                    Label("自動", systemImage: "wand.and.rays")
                }
                .secondaryButton()
                Button {
                    onNext()
                } label: {
                    Label("切り抜く", systemImage: "crop")
                        .frame(maxWidth: .infinity)
                }
                .primaryButton()
            }
            .controlSize(.large)
            .padding([.horizontal, .bottom], 20)
        }
        .onAppear {
            showBends = shape.bends.contains { $0 != .zero }
        }
    }

    private func fitted(in size: CGSize) -> CGRect {
        let scale = min(size.width / image.size.width, size.height / image.size.height)
        let w = image.size.width * scale
        let h = image.size.height * scale
        return CGRect(x: (size.width - w) / 2, y: (size.height - h) / 2, width: w, height: h)
    }

    private func screen(_ p: CGPoint, _ frame: CGRect) -> CGPoint {
        CGPoint(x: frame.minX + p.x * frame.width, y: frame.minY + p.y * frame.height)
    }

    /// 辺（上・右・下・左）の中央の (u, v)
    private func unitMiddle(_ i: Int) -> (Double, Double) {
        switch i {
        case 0: return (0.5, 0)
        case 1: return (1, 0.5)
        case 2: return (0.5, 1)
        default: return (0, 0.5)
        }
    }

    private func middle(_ i: Int) -> CGPoint {
        let uv = unitMiddle(i)
        let p = shape.mapper().point(uv.0, uv.1)
        return CGPoint(x: p.x, y: p.y)
    }

    private func straightMiddle(_ i: Int) -> CGPoint {
        var flat = shape
        flat.bends[i] = .zero
        let uv = unitMiddle(i)
        let p = flat.mapper().point(uv.0, uv.1)
        return CGPoint(x: p.x, y: p.y)
    }

    private func outline(_ frame: CGRect) -> Path {
        let mapper = shape.mapper()
        var path = Path()
        var started = false
        let steps = 24
        for side in 0..<4 {
            for s in 0...steps {
                let t = Double(s) / Double(steps)
                let p: (x: Double, y: Double)
                switch side {
                case 0: p = mapper.point(t, 0)
                case 1: p = mapper.point(1, t)
                case 2: p = mapper.point(1 - t, 1)
                default: p = mapper.point(0, 1 - t)
                }
                let q = screen(CGPoint(x: p.x, y: p.y), frame)
                if started {
                    path.addLine(to: q)
                } else {
                    path.move(to: q)
                    started = true
                }
            }
        }
        path.closeSubpath()
        return path
    }

    /// 指の位置に飛ばず、動かした量だけ点を動かす
    private func handle(at position: CGPoint, size: CGFloat,
                        move: @escaping (CGPoint) -> Void,
                        start: @escaping () -> CGPoint,
                        frame: @escaping () -> CGRect) -> some View {
        Circle()
            .fill(Color.white.opacity(0.85))
            .overlay(Circle().stroke(Color.appAccent, lineWidth: 3))
            .frame(width: size, height: size)
            .frame(width: 44, height: 44)
            .contentShape(Circle())
            .position(position)
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .global)
                    .onChanged { value in
                        let origin = dragStart ?? start()
                        dragStart = origin
                        let rect = frame()
                        let x = origin.x + value.translation.width / rect.width
                        let y = origin.y + value.translation.height / rect.height
                        move(CGPoint(x: min(max(x, 0), 1), y: min(max(y, 0), 1)))
                    }
                    .onEnded { _ in dragStart = nil }
            )
    }
}

// MARK: - 仕上げ（影取り・赤ペン・シャーペン・手で消す）

private struct CleanView: View {
    let prepared: PagePrepared
    let onBack: () -> Void
    let onSave: (UIImage) -> Void

    @State private var options = CleanOptions()
    @State private var strokes: [EraserStroke] = []
    @State private var current: [CGPoint] = []
    @State private var output: UIImage?
    @State private var erasing = false
    @State private var brush: CGFloat = 14
    @State private var zoom: CGFloat = 1
    @State private var version = 0
    @State private var rendering = false

    var body: some View {
        VStack(spacing: 10) {
            GeometryReader { geo in
                let imageWidth = CGFloat(prepared.flat.width)
                let imageHeight = CGFloat(prepared.flat.height)
                let fit = min(geo.size.width / imageWidth, geo.size.height / imageHeight)
                let scale = fit * zoom
                ScrollView([.horizontal, .vertical]) {
                    canvas(scale: scale)
                        .frame(width: imageWidth * scale, height: imageHeight * scale)
                        .frame(minWidth: geo.size.width, minHeight: geo.size.height)
                }
                .scrollDisabled(erasing)
            }
            controls
        }
        .onAppear { render() }
        .onChange(of: options) { _, _ in render() }
        .onChange(of: strokes) { _, _ in render() }
    }

    @ViewBuilder
    private func canvas(scale: CGFloat) -> some View {
        if let output {
            let image = Image(uiImage: output)
                .resizable()
                .overlay {
                    Path { path in
                        guard let first = current.first else { return }
                        path.move(to: CGPoint(x: first.x * scale, y: first.y * scale))
                        for p in current {
                            path.addLine(to: CGPoint(x: p.x * scale, y: p.y * scale))
                        }
                    }
                    .stroke(Color.pink.opacity(0.5), style: StrokeStyle(lineWidth: brush * 2, lineCap: .round, lineJoin: .round))
                }
            if erasing {
                image.gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            current.append(CGPoint(x: value.location.x / scale, y: value.location.y / scale))
                        }
                        .onEnded { _ in
                            strokes.append(EraserStroke(points: current, radius: brush / scale))
                            current = []
                        }
                )
            } else {
                image
            }
        } else {
            ProgressView()
        }
    }

    private var controls: some View {
        VStack(spacing: 10) {
            HStack {
                Toggle("影取り", isOn: $options.enhance)
                Toggle("赤ペン消し", isOn: $options.removeRed)
                Toggle("シャーペン消し", isOn: $options.removePencil)
            }
            .toggleStyle(.button)
            .font(.subheadline)

            if options.removePencil {
                HStack {
                    Text("弱")
                    // 右に行くほど強く消す
                    Slider(value: Binding(get: { 220 - options.pencilLimit }, set: { options.pencilLimit = 220 - $0 }),
                           in: 40...170, step: 5)
                    Text("強")
                }
                .font(.caption)
            }

            HStack(spacing: 14) {
                Toggle(isOn: $erasing) {
                    Label("指で消す", systemImage: "eraser.fill")
                }
                .toggleStyle(.button)
                if erasing {
                    Slider(value: $brush, in: 5...36)
                } else {
                    Image(systemName: "plus.magnifyingglass")
                    Slider(value: $zoom, in: 1...5)
                }
                Button {
                    _ = strokes.popLast()
                } label: {
                    Image(systemName: "arrow.uturn.backward")
                }
                .accessibilityLabel("1つ戻す")
                .disabled(strokes.isEmpty)
            }
            .font(.subheadline)

            HStack(spacing: 14) {
                Button {
                    onBack()
                } label: {
                    Label("範囲", systemImage: "chevron.left")
                }
                .secondaryButton()
                Button {
                    if let output { onSave(output) }
                } label: {
                    Label("保存", systemImage: "checkmark")
                        .frame(maxWidth: .infinity)
                }
                .primaryButton()
                .disabled(output == nil || rendering)
            }
            .controlSize(.large)
        }
        .padding([.horizontal, .bottom], 16)
    }

    /// 重いので裏で作る。古い結果は捨てる
    private func render() {
        version += 1
        let mine = version
        let prepared = prepared
        let options = options
        let strokes = strokes
        rendering = true
        Task {
            let image = await Task.detached(priority: .userInitiated) { () -> UIImage? in
                prepared.render(options: options, strokes: strokes).uiImage()
            }.value
            if mine == version {
                output = image
                rendering = false
            }
        }
    }
}

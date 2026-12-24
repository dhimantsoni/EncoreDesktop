//
//  Widgets.swift
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/25/26.
//

import Foundation
import UWP
import WindowsFoundation
import WinSDK
import WinUI

/// Short ways to make the WinUI elements the pages are built from.
@MainActor
enum W {
    // MARK: Layout

    static func vbox(spacing: Double = 0, _ children: [UIElement] = []) -> StackPanel {
        let panel = StackPanel()
        panel.spacing = spacing
        children.forEach { panel.children.append($0) }
        return panel
    }

    static func hbox(spacing: Double = 0, _ children: [UIElement] = []) -> StackPanel {
        let panel = vbox(spacing: spacing, children)
        panel.orientation = .horizontal
        return panel
    }

    enum Track { case auto, fill, fixed(Double)
        var length: GridLength {
            switch self {
            case .auto: GridLength(value: 1, gridUnitType: .auto)
            case .fill: GridLength(value: 1, gridUnitType: .star)
            case .fixed(let points): GridLength(value: points, gridUnitType: .pixel)
            }
        }
    }

    /// Elements side by side, each in a column of the given width.
    static func columns(spacing: Double = 0, _ cells: [(Track, FrameworkElement)]) -> Grid {
        let grid = Grid()
        grid.columnSpacing = spacing
        for (i, (width, view)) in cells.enumerated() {
            let column = ColumnDefinition()
            column.width = width.length
            grid.columnDefinitions.append(column)
            Grid.setColumn(view, Int32(i))
            grid.children.append(view)
        }
        return grid
    }

    /// Elements one above the other, each in a row of the given height.
    static func rows(_ cells: [(Track, FrameworkElement)]) -> Grid {
        let grid = Grid()
        for (i, (height, view)) in cells.enumerated() {
            let row = RowDefinition()
            row.height = height.length
            grid.rowDefinitions.append(row)
            Grid.setRow(view, Int32(i))
            grid.children.append(view)
        }
        return grid
    }

    static func insets(_ left: Double, _ top: Double, _ right: Double, _ bottom: Double) -> Thickness {
        Thickness(left: left, top: top, right: right, bottom: bottom)
    }

    /// Around a page's content.
    static let pageInsets = insets(32, 8, 32, 32)

    static func corners(_ radius: Double) -> CornerRadius {
        CornerRadius(topLeft: radius, topRight: radius, bottomRight: radius, bottomLeft: radius)
    }

    /// Scrolls `content` up and down; `nearEnd` runs as it gets close to the bottom.
    static func scroller(_ content: UIElement, nearEnd: (@MainActor () -> Void)? = nil) -> ScrollViewer {
        let scroller = ScrollViewer()
        scroller.content = content
        scroller.verticalScrollBarVisibility = .auto
        scroller.horizontalScrollBarVisibility = .disabled
        if let nearEnd {
            scroller.viewChanged.addHandler { sender, _ in
                guard let view = sender as? ScrollViewer,
                      view.scrollableHeight - view.verticalOffset < 800 else { return }
                MainActor.assumeIsolated { nearEnd() }
            }
        }
        return scroller
    }

    /// Scrolls `content` sideways, without a scroll bar.
    static func strip(_ content: UIElement) -> ScrollViewer {
        let scroller = ScrollViewer()
        scroller.content = content
        scroller.horizontalScrollBarVisibility = .hidden
        scroller.horizontalScrollMode = .enabled
        scroller.verticalScrollBarVisibility = .disabled
        scroller.verticalScrollMode = .disabled
        return scroller
    }

    static func show(_ element: UIElement, _ visible: Bool) {
        element.visibility = visible ? .visible : .collapsed
    }

    // MARK: Motion

    /// Changes to the element's opacity fade from now on.
    static func fades(_ element: UIElement, seconds: Double = 0.15) {
        let transition = ScalarTransition()
        transition.duration = TimeSpan(duration: Int64(seconds * 10_000_000))
        element.opacityTransition = transition
    }

    /// New content slides up a little as it appears.
    static func entrance() -> TransitionCollection {
        let entrance = EntranceThemeTransition()
        entrance.fromHorizontalOffset = 0
        entrance.fromVerticalOffset = 20
        let transitions = TransitionCollection()
        transitions.append(entrance)
        return transitions
    }

    /// Runs with true as the pointer comes over the element, and false once it has left.
    static func onHover(_ element: UIElement, _ action: @escaping @MainActor (Bool) -> Void) {
        element.pointerEntered.addHandler { _, _ in MainActor.assumeIsolated { action(true) } }
        element.pointerExited.addHandler { _, _ in MainActor.assumeIsolated { action(false) } }
        element.pointerCanceled.addHandler { _, _ in MainActor.assumeIsolated { action(false) } }
    }


    // MARK: Text

    enum Font { case caption, body, strong, section, title
        var size: Double {
            switch self {
            case .caption: 12
            case .body, .strong: 14
            case .section: 20
            case .title: 32
            }
        }
        var weight: UInt16 { self == .caption || self == .body ? 400 : 600 }
    }

    /// `dim` text is the secondary line under a title. It's done with opacity, so it follows
    /// the light and dark themes by itself.
    static func label(_ text: String, _ font: Font = .body, dim: Bool = false, lines: Int32 = 1) -> TextBlock {
        let label = TextBlock()
        label.text = text
        label.fontSize = font.size
        label.fontWeight = FontWeight(weight: font.weight)
        label.maxLines = lines
        label.textWrapping = lines == 1 ? .noWrap : .wrap
        label.textTrimming = .characterEllipsis
        if dim { label.opacity = 0.65 }
        return label
    }

    /// A character of Windows' icon font.
    static func icon(_ glyph: String, size: Double = 16) -> TextBlock {
        let icon = TextBlock()
        icon.text = glyph
        icon.fontFamily = FontFamily("Segoe Fluent Icons,Segoe MDL2 Assets")
        icon.fontSize = size
        icon.verticalAlignment = .center
        icon.horizontalAlignment = .center
        return icon
    }

    // MARK: Buttons

    static func button(_ title: String, icon glyph: String? = nil, accent: Bool = false,
                       action: @escaping @MainActor () -> Void) -> Button {
        let button = Button()
        if let glyph {
            button.content = hbox(spacing: 8, [icon(glyph, size: 14), label(title, .strong)])
            button.padding = insets(18, 8, 20, 9)
            AutomationProperties.setName(button, title)
        } else {
            button.content = label(title)
        }
        button.cornerRadius = corners(6)
        if accent, let style = resource("AccentButtonStyle") as? Style { button.style = style }
        onClick(button, action)
        return button
    }

    /// A flat button showing only an icon; its tooltip also names it for screen readers.
    static func iconButton(_ glyph: String, tooltip: String, size: Double = 16,
                           action: @escaping @MainActor () -> Void) -> Button {
        let button = Button()
        button.content = icon(glyph, size: size)
        flatten(button)
        button.cornerRadius = corners(8)
        button.padding = insets(9, 9, 9, 9)
        describe(button, tooltip)
        onClick(button, action)
        return button
    }

    /// Anything as a button, with the hover and pressed looks of a flat one.
    static func clickable(_ content: UIElement, padding: Double = 8, name: String,
                          action: @escaping @MainActor () -> Void) -> Button {
        let button = Button()
        button.content = content
        flatten(button)
        button.cornerRadius = corners(8)
        button.padding = insets(padding, padding, padding, padding)
        button.horizontalContentAlignment = .stretch
        AutomationProperties.setName(button, name)
        onClick(button, action)
        return button
    }

    static func onClick(_ button: ButtonBase, _ action: @escaping @MainActor () -> Void) {
        button.click.addHandler { _, _ in MainActor.assumeIsolated { action() } }
    }

    /// Size a window in layout units, which follow the display's scaling, but keep it on the screen.
    static func resize(_ window: Window, width: Double, height: Double) {
        let scale = Double(GetDpiForSystem()) / 96
        let width = min(width * scale, Double(GetSystemMetrics(SM_CXSCREEN)) * 0.9)
        let height = min(height * scale, Double(GetSystemMetrics(SM_CYSCREEN)) * 0.85)
        try? window.appWindow.resize(SizeInt32(width: Int32(width), height: Int32(height)))
    }

    /// The tooltip, and the name screen readers say.
    static func describe(_ element: FrameworkElement, _ text: String) {
        ToolTipService.setToolTip(element, text)
        AutomationProperties.setName(element, text)
    }

    /// See-through until pointed at. The states' colours have to be replaced too: a button's own
    /// hover colour is nearly the page's, so the button would seem to vanish under the pointer.
    static func flatten(_ button: Button) {
        let clear = SolidColorBrush(Color(a: 0, r: 0, g: 0, b: 0))
        button.background = clear
        button.borderThickness = insets(0, 0, 0, 0)
        guard let resources = button.resources else { return }
        let hover = brush("SubtleFillColorSecondaryBrush") ?? clear
        let pressed = brush("SubtleFillColorTertiaryBrush") ?? clear
        _ = resources.insert("ButtonBackgroundPointerOver", hover)
        _ = resources.insert("ButtonBackgroundPressed", pressed)
        _ = resources.insert("ButtonBackgroundDisabled", clear)
        for state in ["PointerOver", "Pressed", "Disabled"] {
            _ = resources.insert("ButtonBorderBrush\(state)", clear)
        }
    }

    static let white = Color(a: 255, r: 255, g: 255, b: 255)
    static func solid(_ color: Color) -> SolidColorBrush { SolidColorBrush(color) }

    // MARK: Theme

    static func resource(_ key: String) -> Any? {
        guard let resources = Application.current?.resources, resources.hasKey(key) else { return nil }
        return resources.lookup(key)
    }

    static func brush(_ key: String) -> Brush? { resource(key) as? Brush }

    // MARK: Status

    static func spinner() -> ProgressRing {
        let ring = ProgressRing()
        ring.isActive = true
        ring.width = 32
        ring.height = 32
        ring.horizontalAlignment = .center
        ring.margin = insets(0, 24, 0, 24)
        return ring
    }

    /// What an empty page says: an icon, a title and what to do about it, with a button for it.
    static func status(_ title: String, _ detail: String? = nil, icon glyph: String,
                       button: (title: String, action: @MainActor () -> Void)? = nil) -> StackPanel {
        let heading = label(title, .section, lines: 4)
        heading.textAlignment = .center
        let picture = icon(glyph, size: 40)
        picture.foreground = brush("TextFillColorTertiaryBrush") ?? picture.foreground
        let view = vbox(spacing: 10, [picture, heading])
        if let detail {
            let line = label(detail, dim: true, lines: 4)
            line.textAlignment = .center
            view.children.append(line)
        }
        if let button {
            let button = W.button(button.title, accent: true, action: button.action)
            button.horizontalAlignment = .center
            button.margin = insets(0, 8, 0, 0)
            view.children.append(button)
        }
        view.margin = insets(24, 80, 24, 24)
        view.horizontalAlignment = .center
        view.maxWidth = 520
        return view
    }
}

/// Icons from Segoe Fluent Icons.
enum Glyph {
    static let play = "\u{F5B0}", pause = "\u{F8AE}", previous = "\u{E892}", next = "\u{E893}"
    static let repeatAll = "\u{E8EE}", repeatOne = "\u{E8ED}"
    static let shuffle = "\u{E8B1}", left = "\u{E76B}", right = "\u{E76C}"
    static let volume = "\u{E767}", mute = "\u{E74F}", queue = "\u{E90B}", lyrics = "\u{E8BD}"
    static let back = "\u{E72B}", menu = "\u{E700}", settings = "\u{E713}"
    static let person = "\u{E77B}", error = "\u{E783}", search = "\u{E721}", music = "\u{E8D6}", heart = "\u{EB51}"
}

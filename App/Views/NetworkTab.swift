import SwiftUI
import OpenWrtKit

/// Network tab (spec 3.4): pages come from the registry — the DHCP/DNS
/// split, wireless presence and everything else follow the snapshot.
struct NetworkTabScreen: View {
    @Environment(RouterStore.self) private var store
    @Binding var showingRouterPicker: Bool

    private var pages: [PageDescriptor] {
        store.tabs.first { $0.tab == .network }?.pages ?? []
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    RouterChromeHeader(showingRouterPicker: $showingRouterPicker)
                }
                if let capability = store.capability {
                    Section {
                        SummaryBanner(summary: SummaryEngine.network(
                            upstreamUp: capability.upstream.flatMap { upstream in
                                capability.interfaces.first { $0.name == upstream.interfaceName }?.up
                            },
                            interfacesUp: capability.interfaces.filter { $0.up == true }.count,
                            interfacesTotal: capability.interfaces.count,
                            leaseCount: store.leases.count))
                            .summaryRow()
                    }
                }
                Section {
                    NavigationLink {
                        DevicesView()
                    } label: {
                        Label("设备管理", systemImage: "iphone.gen3")
                    }
                }
                if pages.isEmpty {
                    EmptyStateView(title: "暂无网络页面", message: "发现完成后，这里会按这台路由器实际的网络菜单生成入口。", symbol: "network.slash")
                } else {
                    Section("网络") {
                        ForEach(pages) { page in
                            NavigationLink {
                                PageDestination(page: page)
                            } label: {
                                HStack {
                                    Label(page.title, systemImage: Self.symbol(for: page.kind))
                                    Spacer()
                                    if page.isGenericFallback { StatusBadge(title: "通用页") }
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("网络")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    static func symbol(for kind: PageKind) -> String {
        switch kind {
        case .interfaces: return "rectangle.connected.to.line.below"
        case .staticRoutes: return "arrow.triangle.branch"
        case .dhcp, .dns: return "server.rack"
        case .diagnostics: return "stethoscope"
        case .speedTest: return "gauge.with.dots.needle.67percent"
        case .sqm: return "arrow.left.and.right"
        case .firewallConfig: return "shield"
        case .upnp: return "arrow.up.forward.app"
        case .bandwidthMonitor: return "chart.bar"
        case .wireless: return "wifi"
        default: return "network"
        }
    }
}

// MARK: - Interfaces

struct InterfacesView: View {
    @Environment(RouterStore.self) private var store
    @State private var state: LoadState<[CollectedRouterSnapshot.InterfaceState]> = .loading

    var body: some View {
        List {
            switch state {
            case .loading:
                ProgressView("正在读取接口…")
            case .failed(let message):
                ErrorStateView(message: message) { Task { await load() } }
            case .loaded(let interfaces):
                if interfaces.isEmpty {
                    EmptyStateView(title: "无接口数据", message: "路由器未报告任何接口。")
                } else {
                    Section {
                        SummaryBanner(summary: SummaryEngine.interfaces(
                            up: interfaces.filter { $0.up == true }.count, total: interfaces.count))
                            .summaryRow()
                    }
                    Section {
                        ForEach(interfaces, id: \.name) { iface in
                            InterfaceCard(iface: iface)
                                .listRowInsets(EdgeInsets())
                                .listRowBackground(Color.clear)
                        }
                    }
                }
                Section("网络设备（配置）") {
                    NavigationLink {
                        UCIConfigView(title: "网络配置", configNames: ["network"])
                    } label: {
                        Label("网桥、端口与 VLAN 配置", systemImage: "rectangle.3.group")
                    }
                    NavigationLink {
                        ConfigEditorView(configName: "network", title: "接口配置")
                    } label: {
                        Label("编辑接口配置（协议、地址、网关、DHCP 服务器）", systemImage: "square.and.pencil")
                    }
                }
            }
        }
        .navigationTitle("接口")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private func load() async {
        guard let client = store.readClient else { state = .failed("未连接路由器。"); return }
        state = .loading
        do { state = .loaded(try await client.interfaces()) }
        catch { state = .failed(FriendlyError.message(error)) }
    }
}

/// One interface as a phone card (package E, standard 5): name and
/// state first, addresses prominent, the rest quiet — the desktop
/// table's information, re-laid for a small screen.
private struct InterfaceCard: View {
    let iface: CollectedRouterSnapshot.InterfaceState

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            HStack(spacing: AppSpacing.sm) {
                Text(iface.name).font(AppTypography.rowTitle)
                Spacer()
                StatusBadge(title: iface.up == true ? L10n.string("已连接") : L10n.string("未连接"),
                            good: iface.up == true)
            }
            ForEach(iface.ipv4, id: \.self) { address in
                Text(address).font(AppTypography.reading.weight(.semibold)).monospacedDigit()
            }
            if let proto = iface.proto { detailRow("协议", proto) }
            if let device = iface.l3Device ?? iface.device { detailRow("设备", device) }
            ForEach(iface.ipv6, id: \.self) { address in
                HStack(spacing: AppSpacing.sm) {
                    TermLabel(text: "IPv6", term: "IPv6")
                        .font(AppTypography.secondary).foregroundStyle(AppPalette.muted)
                    Spacer(minLength: AppSpacing.sm)
                    Text(address).font(AppTypography.secondary).foregroundStyle(AppPalette.muted)
                        .multilineTextAlignment(.trailing)
                }
            }
            ForEach(iface.dns, id: \.self) { server in
                detailRow("DNS", server)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AppSpacing.md)
        .background(AppPalette.surface, in: RoundedRectangle(cornerRadius: AppRadius.md))
    }

    private func detailRow(_ label: String, _ value: String) -> some View {
        HStack(spacing: AppSpacing.sm) {
            Text(L10n.key(label)).font(AppTypography.secondary).foregroundStyle(AppPalette.muted)
            Spacer(minLength: AppSpacing.sm)
            Text(value).font(AppTypography.secondary).foregroundStyle(AppPalette.muted)
                .multilineTextAlignment(.trailing)
        }
    }
}

// MARK: - Static routes

struct StaticRoutesView: View {
    @Environment(RouterStore.self) private var store

    var body: some View {
        // Only the route-shaped sections of the network config
        // (audit U3): the full config — interfaces, devices, switch
        // — lives on the interfaces page, and this page no longer
        // wears a routes title over all of it.
        UCIConfigView(title: "静态路由", configNames: ["network"],
                      sectionTypesFilter: ["route", "route6", "rule", "rule6"])
            .navigationTitle("静态路由")
    }
}

// MARK: - DHCP / DNS

struct DHCPView: View {
    @Environment(RouterStore.self) private var store
    let merged: Bool
    @State private var state: LoadState<RouterConfiguration?> = .loading
    @State private var localization: LuciLocalization = .source

    var body: some View {
        List {
            Section {
                SummaryBanner(summary: SummaryEngine.dhcp(leaseCount: store.leases.count))
                    .summaryRow()
            }
            Section {
                if store.leases.isEmpty {
                    EmptyStateView(title: "暂无租约", message: "当前没有已分配的 DHCP 租约。")
                } else {
                    ForEach(store.leases) { lease in
                        VStack(alignment: .leading, spacing: AppSpacing.xs) {
                            HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                                Text(lease.hostname).font(AppTypography.rowTitle)
                                Spacer(minLength: AppSpacing.sm)
                                Text(lease.address).font(AppTypography.rowTitle).monospacedDigit()
                            }
                            HStack(spacing: AppSpacing.sm) {
                                Text(lease.mac).font(AppTypography.metadata).foregroundStyle(AppPalette.muted)
                                Spacer()
                                // LuCI reports remaining seconds; only
                                // plausible remainders are shown, so an
                                // absolute timestamp is never misread.
                                if let expires = lease.expires, expires >= 0, expires <= 7 * 86400 {
                                    Text(L10n.format("剩余 %@", FormatHelpers.uptime(TimeInterval(expires))))
                                        .font(AppTypography.metadata).foregroundStyle(AppPalette.muted)
                                }
                            }
                        }
                    }
                }
            } header: {
                TermLabel(text: "已分配租约", term: "DHCP 租约")
            }
            switch state {
            case .loading:
                ProgressView("正在读取 DHCP 配置…")
            case .failed(let message):
                ErrorStateView(message: message) { Task { await load() } }
            case .loaded(let configuration):
                if let configuration {
                    let sections = GenericPageModel.sections(from: configuration, localizer: localization)
                    let hosts = sections.filter { $0.type == "host" }
                    let pools = sections.filter { $0.type == "dhcp" }
                    if !hosts.isEmpty {
                        Section("静态租约") {
                            ForEach(hosts) { section in
                                ForEach(section.rows) { row in
                                    LabeledContent(row.displayKey, value: row.valueText)
                                }
                            }
                        }
                    }
                    if !pools.isEmpty {
                        Section("地址池") {
                            ForEach(pools) { section in
                                LabeledContent(section.title, value: L10n.format("%lld 项设置", section.rows.count))
                            }
                        }
                    }
                    if merged {
                        Section("DNS（与 DHCP 同页）") {
                            ForEach(sections.filter { $0.type == "dnsmasq" }) { section in
                                ForEach(section.rows) { row in
                                    LabeledContent(row.displayKey, value: row.valueText)
                                }
                            }
                        }
                    }
                }
            }
            Section {
                NavigationLink {
                    StaticLeaseEditorView()
                } label: {
                    Label("管理静态租约", systemImage: "square.and.pencil")
                }
                NavigationLink {
                    UCIConfigView(title: "DHCP 完整配置", configNames: ["dhcp"])
                } label: {
                    Label("查看全部 DHCP 配置", systemImage: "list.bullet.rectangle")
                }
            }
        }
        .navigationTitle(merged ? L10n.key("DHCP 与 DNS") : "DHCP")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private func load() async {
        guard let client = store.readClient else { state = .failed("未连接路由器。"); return }
        state = .loading
        localization = await client.localization()
        do { state = .loaded(try await client.configuration("dhcp")) }
        catch { state = .failed(FriendlyError.message(error)) }
    }
}

struct DNSView: View {
    var body: some View {
        UCIConfigView(title: "DNS", configNames: ["dhcp"], sectionTypeFilter: "dnsmasq")
    }
}

// MARK: - Diagnostics (query-only tools)

struct NetworkDiagnosticsView: View {
    @Environment(RouterStore.self) private var store
    @State private var target = ""
    @State private var tool = 0
    @State private var output: String?
    @State private var running = false
    @State private var error: String?

    private var isValidTarget: Bool {
        let trimmed = target.trimmingCharacters(in: .whitespaces)
        return !trimmed.isEmpty && trimmed.count <= 253 && trimmed.allSatisfy {
            $0.isLetter || $0.isNumber || $0 == "." || $0 == "-" || $0 == ":" || $0 == "_"
        }
    }

    var body: some View {
        List {
            Section("工具") {
                Picker("工具", selection: $tool) {
                    Text("Ping").tag(0)
                    Text("路由追踪").tag(1)
                    Text("域名查询").tag(2)
                }
                .pickerStyle(.segmented)
                TextField("主机名或 IP 地址", text: $target)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button {
                    Task { await run() }
                } label: {
                    if running { ProgressView() } else { Text("开始查询") }
                }
                .disabled(!isValidTarget || running)
            }
            if let error {
                ErrorStateView(message: error)
            }
            if let output {
                if tool == 0 {
                    Section {
                        SummaryBanner(summary: pingSummary(output))
                            .summaryRow()
                    }
                }
                RawDataSection(title: "原始输出") {
                    Text(output).font(AppTypography.metadata.monospaced())
                        .textSelection(.enabled)
                }
            }
        }
        .navigationTitle("网络诊断")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// A one-line verdict over the raw ping output; the output itself
    /// stays available in the raw-data section below.
    private func pingSummary(_ output: String) -> PageSummary {
        if output.contains("100% packet loss") {
            return PageSummary(headline: L10n.string("目标不可达：探测都没有回应"), tone: .bad)
        }
        if output.contains("0% packet loss") {
            return PageSummary(headline: L10n.string("目标可达：探测全部有回应"), tone: .good)
        }
        return PageSummary(headline: L10n.string("查询完成，详细结果见原始输出"), tone: .neutral)
    }

    private func run() async {
        guard let client = store.readClient, isValidTarget else { return }
        running = true
        error = nil
        output = nil
        defer { running = false }
        let host = target.trimmingCharacters(in: .whitespaces)
        do {
            switch tool {
            case 0: output = try await client.exec(command: "/bin/ping", arguments: ["-c", "4", "-W", "2", host])
            case 1: output = try await client.exec(command: "/bin/traceroute", arguments: ["-m", "15", "-w", "2", host])
            default: output = try await client.exec(command: "/usr/bin/nslookup", arguments: [host])
            }
        } catch {
            self.error = FriendlyError.message(error)
        }
    }
}

// MARK: - Speed test (component check only — no execution channel yet)

/// Honest placeholder (audit F3): the app has no speed-test
/// execution channel, so this page says exactly that. Detection is
/// per-component and factual — an init.d service named for iperf
/// means the iPerf3 service, and netspeedtest is reported as its
/// own component. The previous version OR-ed the netspeedtest menu
/// into the iPerf3 verdict, reporting a component that was not
/// there; that mislabel is removed, along with the fake "results"
/// framing.
struct SpeedTestView: View {
    @Environment(RouterStore.self) private var store
    @State private var state: LoadState<Components> = .loading

    private struct Components {
        var iperf3Service: Bool
        var netspeedtestService: Bool
    }

    var body: some View {
        List {
            switch state {
            case .loading:
                ProgressView("正在检查测速组件…")
            case .failed(let message):
                ErrorStateView(message: message) { Task { await load() } }
            case .loaded(let components):
                Section("路由器上的测速组件") {
                    LabeledContent("iPerf3 服务", value: components.iperf3Service ? L10n.string("已检出") : L10n.string("未检出"))
                    LabeledContent("netspeedtest 组件", value: components.netspeedtestService ? L10n.string("已检出") : L10n.string("未检出"))
                    Text("检出只说明路由器装有对应组件，不代表 App 能执行测速。")
                        .font(AppTypography.secondary).foregroundStyle(AppPalette.muted)
                }
                Section {
                    EmptyStateView(title: "App 内测速暂不可用", message: "当前版本尚未接入测速的执行通道，无法在 App 内发起测速，也没有历史结果可显示。", symbol: "gauge.with.dots.needle.67percent")
                }
            }
        }
        .navigationTitle("网速测试")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private func load() async {
        guard let client = store.readClient else { state = .failed("未连接路由器。"); return }
        state = .loading
        do {
            let services = try await client.serviceList()
            state = .loaded(Components(
                iperf3Service: services.contains { $0.name.contains("iperf") },
                netspeedtestService: services.contains { $0.name.contains("netspeedtest") }))
        } catch { state = .failed(FriendlyError.message(error)) }
    }
}

// MARK: - Firewall configuration (read-only)

struct FirewallConfigView: View {
    @Environment(RouterStore.self) private var store
    @State private var state: LoadState<RouterConfiguration?> = .loading
    @State private var localization: LuciLocalization = .source

    private static let groupTitles: [(type: String, title: String)] = [
        ("defaults", "常规与默认策略"), ("zone", "区域"), ("forwarding", "区域转发"),
        ("redirect", "端口转发"), ("rule", "通信规则"), ("snat", "NAT 规则"),
        ("ipset", "IP 集"), ("include", "自定义与包含")
    ]

    var body: some View {
        List {
            switch state {
            case .loading:
                ProgressView("正在读取防火墙配置…")
            case .failed(let message):
                ErrorStateView(message: message) { Task { await load() } }
            case .loaded(let configuration):
                if let configuration {
                    let sections = GenericPageModel.sections(from: configuration, localizer: localization)
                    Section {
                        SummaryBanner(summary: SummaryEngine.genericConfig(
                            sections: sections.count,
                            rows: sections.reduce(0) { $0 + $1.rows.count }))
                            .summaryRow()
                    }
                    ForEach(Self.groupTitles, id: \.type) { group in
                        let groupSections = sections.filter { $0.type == group.type }
                        if !groupSections.isEmpty {
                            Section(group.title) {
                                ForEach(groupSections) { section in
                                    CollapsibleGroup(title: section.title, detail: "\(section.rows.count) 项") {
                                        ForEach(section.rows) { row in
                                            LabeledContent(row.displayKey, value: row.valueText)
                                        }
                                    }
                                    .listRowInsets(EdgeInsets())
                                }
                            }
                        }
                    }
                    let known = Set(Self.groupTitles.map(\.type))
                    let others = sections.filter { !known.contains($0.type) }
                    if !others.isEmpty {
                        Section("其他") {
                            ForEach(others) { section in
                                LabeledContent(section.title, value: L10n.format("%lld 项", section.rows.count))
                            }
                        }
                    }
                    Section("快捷编辑") {
                        NavigationLink {
                            PortForwardEditorView()
                        } label: {
                            Label("管理端口转发规则", systemImage: "arrow.left.arrow.right")
                        }
                    }
                }
            }
        }
        .navigationTitle("防火墙")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink {
                    ConfigEditorView(configName: "firewall", title: "防火墙")
                } label: {
                    Label("编辑", systemImage: "square.and.pencil")
                }
            }
        }
        .task { await load() }
    }

    private func load() async {
        guard let client = store.readClient else { state = .failed("未连接路由器。"); return }
        state = .loading
        localization = await client.localization()
        do { state = .loaded(try await client.configuration("firewall")) }
        catch { state = .failed(FriendlyError.message(error)) }
    }
}

/// Dedicated editor for firewall port-forwarding (`redirect`) rules:
/// add, edit, toggle, and delete DNAT rules through the L4 transaction gate.
struct PortForwardEditorView: View {
    @Environment(RouterStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var original: RouterConfiguration?
    @State private var rules: [ConfigurationSection] = []
    @State private var error: String?
    @State private var plan: PlanPresentation?
    @State private var planError: String?

    private static let tcpUdpValue = ["tcp", "udp"].joined(separator: " ")

    private static var protocolPresets: [(value: String, label: String)] {
        [
            (tcpUdpValue, "TCP 与 UDP"),
            ("tcp", "TCP"),
            ("udp", "UDP"),
        ]
    }

    private var hasValidationIssue: Bool {
        rules.contains { rule in
            let extPort = (rule.values["src_dport"]?.stringValue ?? "").trimmingCharacters(in: .whitespaces)
            let destIP = (rule.values["dest_ip"]?.stringValue ?? "").trimmingCharacters(in: .whitespaces)
            return extPort.isEmpty || destIP.isEmpty
        }
    }

    var body: some View {
        List {
            if let error {
                ErrorStateView(message: error) { Task { await load() } }
            } else if original != nil {
                if rules.isEmpty {
                    EmptyStateView(
                        title: "暂无端口转发规则",
                        message: "点击下方按钮新增端口转发（DNAT）规则，保存前可预览完整变更。",
                        symbol: "arrow.left.arrow.right"
                    )
                }
                ForEach($rules) { $rule in
                    let proto = rule.values["proto"]?.stringValue ?? Self.tcpUdpValue
                    let extPort = (rule.values["src_dport"]?.stringValue ?? "").trimmingCharacters(in: .whitespaces)
                    let destIP = (rule.values["dest_ip"]?.stringValue ?? "").trimmingCharacters(in: .whitespaces)
                    Section(sectionTitle(for: rule)) {
                        Toggle("启用此规则", isOn: enabledBinding($rule))
                        TextField("规则名称", text: stringBinding($rule, "name"))
                            .autocorrectionDisabled()
                        Picker("协议", selection: stringBinding($rule, "proto", defaultValue: Self.tcpUdpValue)) {
                            ForEach(Self.protocolPresets, id: \.value) { preset in
                                Text(L10n.key(preset.label)).tag(preset.value)
                            }
                            if !Self.protocolPresets.contains(where: { $0.value == proto }) {
                                Text(proto).tag(proto)
                            }
                        }
                        TextField("外部端口（如 8080 或 8000-8010）", text: stringBinding($rule, "src_dport"))
                            .keyboardType(.numbersAndPunctuation)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                        TextField("内部 IP 地址（如 192.168.1.100）", text: stringBinding($rule, "dest_ip"))
                            .keyboardType(.numbersAndPunctuation)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                        TextField("内部端口（留空则同外部端口）", text: stringBinding($rule, "dest_port"))
                            .keyboardType(.numbersAndPunctuation)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                        if extPort.isEmpty || destIP.isEmpty {
                            Text("请填写外部端口与内部 IP 地址。")
                                .font(AppTypography.secondary)
                                .foregroundStyle(AppPalette.orange)
                        }
                        Button(role: .destructive) {
                            AppHaptics.warning()
                            rules.removeAll { $0.id == rule.id }
                        } label: {
                            Label("删除此规则", systemImage: "trash")
                        }
                    }
                }
                Section {
                    Button {
                        AppHaptics.selection()
                        var number = rules.count + 1
                        var id = "redirect\(number)"
                        while rules.contains(where: { $0.id == id }) { number += 1; id = "redirect\(number)" }
                        rules.append(ConfigurationSection(
                            id: id,
                            type: "redirect",
                            anonymous: true,
                            values: [
                                "name": .string(""),
                                "target": .string("DNAT"),
                                "src": .string("wan"),
                                "dest": .string("lan"),
                                "proto": .string(Self.tcpUdpValue),
                                "src_dport": .string(""),
                                "dest_ip": .string(""),
                                "dest_port": .string(""),
                                "enabled": .string("1"),
                            ]
                        ))
                    } label: {
                        Label("新增端口转发规则", systemImage: "plus.circle")
                    }
                    if let planError {
                        Text(planError)
                            .font(AppTypography.secondary)
                            .foregroundStyle(AppPalette.red)
                    }
                }
            } else {
                Section {
                    HStack(spacing: AppSpacing.sm) {
                        ProgressView()
                        Text("正在读取防火墙配置…")
                    }
                    .font(AppTypography.secondary)
                    .foregroundStyle(AppPalette.muted)
                    SkeletonGroup(rows: 3)
                        .listRowInsets(EdgeInsets())
                }
            }
        }
        .navigationTitle("端口转发")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("保存") { preparePlan() }
                    .disabled(original == nil || hasValidationIssue)
            }
        }
        .task { await load() }
        .sheet(item: $plan) { presentation in
            TransactionConfirmationView(
                plan: presentation.plan,
                reloadServices: ConfigReloadMap.services(for: "firewall")
            ) {
                dismiss()
            }
        }
    }

    private func sectionTitle(for rule: ConfigurationSection) -> String {
        let name = (rule.values["name"]?.stringValue ?? "").trimmingCharacters(in: .whitespaces)
        let extPort = (rule.values["src_dport"]?.stringValue ?? "").trimmingCharacters(in: .whitespaces)
        if !name.isEmpty && !extPort.isEmpty { return "\(name) · :\(extPort)" }
        if !name.isEmpty { return name }
        if !extPort.isEmpty { return ":\(extPort)" }
        return rule.id
    }

    private func stringBinding(_ rule: Binding<ConfigurationSection>, _ key: String, defaultValue: String = "") -> Binding<String> {
        Binding(
            get: { rule.wrappedValue.values[key]?.stringValue ?? defaultValue },
            set: { newValue in
                if newValue.isEmpty && key == "dest_port" {
                    rule.wrappedValue.values[key] = nil
                } else {
                    rule.wrappedValue.values[key] = .string(newValue)
                }
            }
        )
    }

    private func enabledBinding(_ rule: Binding<ConfigurationSection>) -> Binding<Bool> {
        Binding(
            get: { rule.wrappedValue.values["enabled"]?.stringValue != "0" },
            set: { enabled in
                rule.wrappedValue.values["enabled"] = .string(enabled ? "1" : "0")
            }
        )
    }

    private func preparePlan() {
        guard let original else { return }
        var edited = original
        edited.sections = original.sections.filter { $0.type != "redirect" } + rules
        do {
            plan = try PlanPresentation(plan: ConfigurationPlan(original: original, edited: edited))
            planError = nil
        } catch {
            planError = FriendlyError.message(error)
        }
    }

    private func load() async {
        do {
            let configuration = try await store.configuration("firewall")
            original = configuration
            rules = configuration.sections.filter { $0.type == "redirect" }
            error = nil
        } catch {
            self.error = FriendlyError.message(error)
        }
    }
}

// MARK: - UPnP

/// UPnP page (audit F5): the live port-mapping table is the page's
/// reason to exist — LuCI leads with it — so it leads here too,
/// read from miniupnpd's rpcd object (luci.upnp get_status). The
/// upnpd configuration moves one level down, still fully editable.
/// A router without the luci.upnp object (UPnP not installed) gets
/// an honest "no live channel" note instead of an empty table.
struct UPnPView: View {
    @Environment(RouterStore.self) private var store
    @State private var state: LoadState<[UPnPMapping]> = .loading
    @State private var channelUnavailable = false

    var body: some View {
        List {
            Section {
                switch state {
                case .loading:
                    ProgressView("正在读取活动映射…")
                case .failed(let message):
                    ErrorStateView(message: message) { Task { await load() } }
                case .loaded(let mappings):
                    if channelUnavailable {
                        EmptyStateView(title: "无活动映射通道", message: "这台路由器没有返回 UPnP 活动映射（未安装或未启用 UPnP 服务时如此）。下方配置仍可查看与修改。", symbol: "questionmark.circle")
                    } else if mappings.isEmpty {
                        EmptyStateView(title: "当前没有活动映射", message: "UPnP 服务在运行，但现在没有任何设备通过它打开端口。有设备申请时，映射会出现在这里。", symbol: "arrow.left.arrow.right.square")
                    } else {
                        ForEach(mappings) { mapping in
                            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                                Text(mappingTitle(mapping)).font(AppTypography.rowTitle)
                                Text(mappingDetail(mapping))
                                    .font(AppTypography.secondary).foregroundStyle(AppPalette.muted)
                                if let description = mapping.mappingDescription, !description.isEmpty {
                                    Text(description)
                                        .font(AppTypography.secondary).foregroundStyle(AppPalette.muted)
                                }
                            }
                        }
                    }
                }
            } header: {
                TermLabel(text: "活动端口映射", term: "UPnP")
            }
            if case .loaded(let mappings) = state, !mappings.isEmpty {
                RawDataSection {
                    ForEach(mappings) { mapping in
                        ForEach(mapping.fields.keys.sorted(), id: \.self) { key in
                            LabeledContent(key, value: mapping.fields[key] ?? "")
                        }
                    }
                }
            }
            Section {
                NavigationLink {
                    UCIConfigView(title: "UPnP IGD 和 PCP", configNames: ["upnpd"])
                } label: {
                    Label("UPnP 配置", systemImage: "gearshape")
                }
                Text("活动映射由内网设备自动申请、到期自动回收，不需要手动维护；要限制或关闭 UPnP，去配置里调整。")
                    .font(AppTypography.secondary).foregroundStyle(AppPalette.muted)
            }
        }
        .navigationTitle("UPnP IGD 和 PCP")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .refreshable { await load() }
    }

    private func mappingTitle(_ mapping: UPnPMapping) -> String {
        let external = mapping.externalPort.map(String.init) ?? "?"
        let proto = mapping.protocolName ?? ""
        return proto.isEmpty ? L10n.format("外部端口 %@", external)
                             : L10n.format("外部端口 %@（%@）", external, proto)
    }

    private func mappingDetail(_ mapping: UPnPMapping) -> String {
        let address = mapping.internalAddress ?? "?"
        let port = mapping.internalPort.map(String.init) ?? "?"
        return L10n.format("转发到 %@:%@", address, port)
    }

    private func load() async {
        guard let client = store.adminSecurityClient else {
            state = .failed("未连接路由器。")
            return
        }
        state = .loading
        do {
            state = .loaded(try await client.upnpMappings())
            channelUnavailable = false
        } catch {
            // The object being absent is a router fact, not a read
            // failure: present it as such and keep the config layer.
            channelUnavailable = true
            state = .loaded([])
        }
    }
}

// MARK: - Bandwidth monitor

struct BandwidthView: View {
    @Environment(RouterStore.self) private var store
    @State private var state: LoadState<BandwidthData> = .loading
    /// The router does not expose the nlbwmon accounting helper to
    /// this session at all (component absent): a factual empty
    /// state, not a failure — retrying cannot install a component.
    @State private var componentMissing = false
    @State private var names = DeviceNameStore.shared

    /// The raw dump plus its per-host rollup; the rollup is nil when
    /// the dump's shape is not one the parser recognizes.
    private struct BandwidthData {
        var raw: String
        var report: BandwidthReport?
    }

    private static let hostLimit = 20

    var body: some View {
        List {
            if componentMissing {
                EmptyStateView(title: "未安装流量监控组件",
                               message: "这台路由器没有安装 nlbwmon 流量监控组件（或未向 App 会话开放其数据通道），暂时无法显示流量排行。",
                               symbol: "chart.bar.xaxis")
            }
            switch state {
            case .loading:
                ProgressView("正在读取带宽监控…")
            case .failed(let message):
                ErrorStateView(message: message) { Task { await load() } }
            case .loaded(let data):
                if componentMissing {
                    EmptyView()
                } else if let report = data.report, !report.hosts.isEmpty {
                    Section {
                        SummaryBanner(summary: summary(report))
                            .summaryRow()
                    }
                    Section("按设备用量") {
                        ForEach(report.hosts.prefix(Self.hostLimit)) { host in
                            hostRow(host, report: report)
                        }
                        if report.hosts.count > Self.hostLimit {
                            Text(L10n.format("仅显示用量前 %lld 台，其余 %lld 台见原始数据",
                                             Self.hostLimit, report.hosts.count - Self.hostLimit))
                                .font(AppTypography.metadata).foregroundStyle(AppPalette.muted)
                        }
                    }
                    RawDataSection {
                        Text(data.raw).font(AppTypography.metadata.monospaced()).textSelection(.enabled)
                    }
                } else if data.report != nil {
                    EmptyStateView(title: "暂无流量数据", message: "带宽监控服务未返回数据，可能尚未积累或未启用。", symbol: "chart.bar.xaxis")
                } else {
                    // The dump arrived but its shape is unknown: say
                    // so, keep the raw text, invent nothing.
                    Section {
                        SummaryBanner(summary: PageSummary(
                            headline: L10n.string("已读取流量数据，但格式无法解析出各设备的用量"), tone: .unknown))
                            .summaryRow()
                    }
                    RawDataSection {
                        Text(data.raw).font(AppTypography.metadata.monospaced()).textSelection(.enabled)
                    }
                }
            }
            Section {
                NavigationLink {
                    UCIConfigView(title: "带宽监控配置", configNames: ["nlbwmon"])
                } label: {
                    Label("查看监控配置", systemImage: "list.bullet.rectangle")
                }
            }
        }
        .navigationTitle("带宽监控")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private func summary(_ report: BandwidthReport) -> PageSummary {
        guard let top = report.hosts.first, report.totalBytes > 0 else {
            return PageSummary(headline: L10n.string("本期暂无流量记录"), tone: .neutral)
        }
        let percent = Int(((report.share(of: top) ?? 0) * 100).rounded())
        return PageSummary(
            headline: L10n.format("本期共用 %@，其中「%@」用得最多，占 %lld%%",
                                  FormatHelpers.bytes(report.totalBytes),
                                  displayName(top), Int64(percent)),
            tone: .neutral)
    }

    private func hostRow(_ host: BandwidthHost, report: BandwidthReport) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            HStack(spacing: AppSpacing.sm) {
                Text(displayName(host)).font(AppTypography.rowTitle).lineLimit(1)
                Spacer(minLength: AppSpacing.sm)
                Text(FormatHelpers.bytes(host.totalBytes))
                    .font(AppTypography.rowTitle).monospacedDigit()
            }
            HStack(spacing: AppSpacing.sm) {
                Text(L10n.format("下载 %@ · 上传 %@", FormatHelpers.bytes(host.downloadBytes),
                                 FormatHelpers.bytes(host.uploadBytes)))
                    .font(AppTypography.metadata).foregroundStyle(AppPalette.muted)
                Spacer(minLength: AppSpacing.sm)
                if let share = report.share(of: host) {
                    Text(L10n.format("占 %lld%%", Int64((share * 100).rounded())))
                        .font(AppTypography.metadata).foregroundStyle(AppPalette.muted)
                }
            }
            if let share = report.share(of: host) {
                // A proportion bar, not a health meter: the neutral
                // grade keeps the shared component from implying a
                // verdict about the share.
                MeterBar(fraction: share, grade: .unknown)
            }
        }
        .padding(.vertical, AppSpacing.xs)
    }

    /// The friendliest name available: the user's own note first,
    /// then the DHCP hostname, then the address, then the MAC.
    private func displayName(_ host: BandwidthHost) -> String {
        let routerID = store.activeProfile?.id.uuidString ?? ""
        if let mac = host.mac, let custom = names.name(routerID: routerID, mac: mac) {
            return custom
        }
        if let mac = host.mac,
           let lease = store.leases.first(where: { $0.mac.uppercased() == mac }),
           !lease.hostname.isEmpty, lease.hostname != "*" {
            return lease.hostname
        }
        return host.address ?? host.mac ?? host.id
    }

    private func load() async {
        guard let client = store.readClient else { state = .failed("未连接路由器。"); return }
        state = .loading
        componentMissing = false
        // Data comes through the nlbwmon action helper (the bare
        // nlbw exec is granted to no login session). A refused or
        // failing call is a failure state, not "no data yet" (audit
        // U9): only a successful empty report may present as empty,
        // and a helper the router does not expose at all presents
        // as "component not installed", not as a permission error.
        do {
            guard let raw = try await client.bandwidthDownload() else {
                componentMissing = true
                state = .loaded(BandwidthData(raw: "", report: nil))
                return
            }
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            state = .loaded(BandwidthData(raw: raw, report: trimmed.isEmpty ? BandwidthReport(hosts: [], totalDownload: 0, totalUpload: 0) : BandwidthParser.parse(raw)))
        }
        catch { state = .failed(FriendlyError.message(error)) }
    }
}

// MARK: - Wireless (only generated when the snapshot has radios)

struct WirelessView: View {
    @Environment(RouterStore.self) private var store

    var body: some View {
        List {
            if !store.radios.isEmpty {
                Section {
                    SummaryBanner(summary: SummaryEngine.wireless(
                        radiosOn: store.radios.filter { $0.up == true }.count,
                        radiosTotal: store.radios.count,
                        networkCount: store.radios.reduce(0) { $0 + $1.networks.count }))
                        .summaryRow()
                }
            }
            if let wireless = store.capability?.wireless, wireless.present {
                ForEach(wireless.radios, id: \.name) { radio in
                    Section(radio.name) {
                        LabeledContent("状态", value: radio.up == true ? L10n.string("启用") : L10n.string("未启用"))
                        if let disabled = radio.disabled {
                            LabeledContent("禁用", value: disabled ? L10n.string("是") : L10n.string("否"))
                        }
                        if let band = radio.band {
                            HStack {
                                TermLabel(text: "频段", term: "频段")
                                Spacer()
                                Text(band).foregroundStyle(AppPalette.muted)
                            }
                        }
                    }
                }
            }
            if !store.radios.isEmpty {
                Section {
                    ForEach(store.radios) { radio in
                        ForEach(radio.networks, id: \.self) { ssid in
                            HStack(spacing: AppSpacing.sm) {
                                Image(systemName: "wifi").foregroundStyle(AppPalette.accent)
                                Text(ssid).font(AppTypography.rowTitle)
                                Spacer()
                                Text(radio.name).font(AppTypography.secondary).foregroundStyle(AppPalette.muted)
                            }
                        }
                    }
                } header: {
                    TermLabel(text: "无线网络", term: "SSID")
                }
            }
            Section {
                NavigationLink {
                    WirelessEditorView()
                } label: {
                    Label("编辑无线网络（名称、密码、加密）", systemImage: "square.and.pencil")
                }
                NavigationLink {
                    UCIConfigView(title: "无线配置", configNames: ["wireless"])
                } label: {
                    Label("查看全部无线配置", systemImage: "list.bullet.rectangle")
                }
            }
        }
        .navigationTitle("无线")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink {
                    WirelessEditorView()
                } label: {
                    Label("编辑", systemImage: "square.and.pencil")
                }
            }
        }
    }
}

/// Dedicated editor for OpenWrt wireless networks (`wifi-iface` sections):
/// edits SSID, passphrase, encryption mode, hidden SSID, and enable state
/// through the single L4 transaction gate (`TransactionConfirmationView`).
struct WirelessEditorView: View {
    @Environment(RouterStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var original: RouterConfiguration?
    @State private var ifaces: [ConfigurationSection] = []
    @State private var revealedPasswords: Set<String> = []
    @State private var error: String?
    @State private var plan: PlanPresentation?
    @State private var planError: String?

    private static let encryptionPresets: [(value: String, label: String)] = [
        ("psk2", "WPA2-PSK"),
        ("sae-mixed", "WPA2/WPA3 混合"),
        ("sae", "WPA3-SAE"),
        ("none", "不加密（开放）"),
    ]

    private var hasValidationIssue: Bool {
        ifaces.contains { iface in
            let enc = iface.values["encryption"]?.stringValue ?? "none"
            let key = iface.values["key"]?.stringValue ?? ""
            return enc != "none" && !key.isEmpty && key.count < 8
        }
    }

    var body: some View {
        List {
            if let error {
                ErrorStateView(message: error) { Task { await load() } }
            } else if original != nil {
                if ifaces.isEmpty {
                    EmptyStateView(
                        title: "无无线数据",
                        message: "路由器未返回可编辑的无线网络接口（wifi-iface）。",
                        symbol: "wifi.slash"
                    )
                } else {
                    ForEach($ifaces) { $iface in
                        let enc = iface.values["encryption"]?.stringValue ?? "none"
                        let key = iface.values["key"]?.stringValue ?? ""
                        Section(sectionTitle(for: iface)) {
                            Toggle("启用此无线网络", isOn: enabledBinding($iface))
                            TextField("网络名称（SSID）", text: stringBinding($iface, "ssid"))
                                .autocorrectionDisabled()
                                .textInputAutocapitalization(.never)
                            Picker("加密方式", selection: encryptionBinding($iface)) {
                                ForEach(Self.encryptionPresets, id: \.value) { preset in
                                    Text(L10n.key(preset.label)).tag(preset.value)
                                }
                                if !Self.encryptionPresets.contains(where: { $0.value == enc }) {
                                    Text(enc).tag(enc)
                                }
                            }
                            if enc != "none" {
                                HStack(spacing: AppSpacing.sm) {
                                    if revealedPasswords.contains(iface.id) {
                                        TextField("无线密码", text: stringBinding($iface, "key"))
                                            .autocorrectionDisabled()
                                            .textInputAutocapitalization(.never)
                                    } else {
                                        SecureField("无线密码", text: stringBinding($iface, "key"))
                                            .autocorrectionDisabled()
                                            .textInputAutocapitalization(.never)
                                    }
                                    Button {
                                        AppHaptics.selection()
                                        if revealedPasswords.contains(iface.id) {
                                            revealedPasswords.remove(iface.id)
                                        } else {
                                            revealedPasswords.insert(iface.id)
                                        }
                                    } label: {
                                        Image(systemName: revealedPasswords.contains(iface.id) ? "eye.slash" : "eye")
                                            .foregroundStyle(AppPalette.muted)
                                            .frame(width: 44, height: 44)
                                            .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel(revealedPasswords.contains(iface.id) ? "隐藏密码" : "显示密码")
                                }
                                if !key.isEmpty && key.count < 8 {
                                    Text("密码至少需要 8 位字符。")
                                        .font(AppTypography.secondary)
                                        .foregroundStyle(AppPalette.orange)
                                }
                            }
                            Toggle("隐藏网络", isOn: hiddenBinding($iface))
                        }
                    }
                    Section {
                        Text("修改无线名称或密码后，当前通过 Wi-Fi 连接的设备会短暂断开并需要重新连接。")
                            .font(AppTypography.secondary)
                            .foregroundStyle(AppPalette.muted)
                        if let planError {
                            Text(planError)
                                .font(AppTypography.secondary)
                                .foregroundStyle(AppPalette.red)
                        }
                    }
                }
            } else {
                Section {
                    HStack(spacing: AppSpacing.sm) {
                        ProgressView()
                        Text("正在读取无线配置…")
                    }
                    .font(AppTypography.secondary)
                    .foregroundStyle(AppPalette.muted)
                    SkeletonGroup(rows: 3)
                        .listRowInsets(EdgeInsets())
                }
            }
        }
        .navigationTitle("无线网络设置")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("保存") { preparePlan() }
                    .disabled(original == nil || ifaces.isEmpty || hasValidationIssue)
            }
        }
        .task { await load() }
        .sheet(item: $plan) { presentation in
            TransactionConfirmationView(
                plan: presentation.plan,
                reloadServices: ConfigReloadMap.services(for: "wireless")
            ) {
                dismiss()
            }
        }
    }

    private func sectionTitle(for iface: ConfigurationSection) -> String {
        let ssid = iface.values["ssid"]?.stringValue ?? ""
        let device = iface.values["device"]?.stringValue ?? ""
        if !ssid.isEmpty && !device.isEmpty { return "\(ssid) · \(device)" }
        if !ssid.isEmpty { return ssid }
        if !device.isEmpty { return device }
        return iface.id
    }

    private func stringBinding(_ iface: Binding<ConfigurationSection>, _ key: String) -> Binding<String> {
        Binding(
            get: { iface.wrappedValue.values[key]?.stringValue ?? "" },
            set: { iface.wrappedValue.values[key] = .string($0) }
        )
    }

    private func enabledBinding(_ iface: Binding<ConfigurationSection>) -> Binding<Bool> {
        Binding(
            get: { iface.wrappedValue.values["disabled"]?.stringValue != "1" },
            set: { enabled in
                iface.wrappedValue.values["disabled"] = .string(enabled ? "0" : "1")
            }
        )
    }

    private func hiddenBinding(_ iface: Binding<ConfigurationSection>) -> Binding<Bool> {
        Binding(
            get: { iface.wrappedValue.values["hidden"]?.stringValue == "1" },
            set: { hidden in
                iface.wrappedValue.values["hidden"] = .string(hidden ? "1" : "0")
            }
        )
    }

    private func encryptionBinding(_ iface: Binding<ConfigurationSection>) -> Binding<String> {
        Binding(
            get: { iface.wrappedValue.values["encryption"]?.stringValue ?? "none" },
            set: { newValue in
                iface.wrappedValue.values["encryption"] = .string(newValue)
                if newValue == "none" {
                    iface.wrappedValue.values["key"] = nil
                }
            }
        )
    }

    private func preparePlan() {
        guard let original else { return }
        var edited = original
        let updatedByID = Dictionary(uniqueKeysWithValues: ifaces.map { ($0.id, $0) })
        edited.sections = original.sections.map { section in
            updatedByID[section.id] ?? section
        }
        do {
            plan = try PlanPresentation(plan: ConfigurationPlan(original: original, edited: edited))
            planError = nil
        } catch {
            planError = FriendlyError.message(error)
        }
    }

    private func load() async {
        do {
            let configuration = try await store.configuration("wireless")
            original = configuration
            ifaces = configuration.sections.filter { $0.type == "wifi-iface" }
            error = nil
        } catch {
            self.error = FriendlyError.message(error)
        }
    }
}

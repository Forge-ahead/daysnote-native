import SwiftUI

struct TrashView: View {
    @EnvironmentObject var store: Store
    let onBack: () -> Void
    @State private var localSel: [String] = []
    @State private var remoteSel: [String] = []
    @State private var expanded: String? = nil
    @State private var confirmPurge: String? = nil

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "yyyy/MM/dd HH:mm"; return f
    }()

    private var localIds: [String] { store.trash.map { $0.id } }
    private var remoteIds: [String] { store.remoteTrash.compactMap { $0["id"] as? String } }

    private var expiredIds: [String] {
        store.remoteTrash.filter { item in
            guard let at = (item["deletedAt"] as? NSNumber)?.int64Value else { return false }
            return Date().timeIntervalSince1970 - Double(at) / 1000 > Constants.trashTTL
        }.compactMap { $0["id"] as? String }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 4) {
                NavBar(title: "回收站", back: onBack) {
                    Button(action: { Task { await store.refreshRemoteTrash() } }) {
                        Image(systemName: "arrow.clockwise")
                    }
                }
                Text("删除的事件会先放进这里，随时可以恢复。云端删除标记保留 6 个月；超过期限可永久清除（不可恢复）。")
                    .font(.system(size: 12)).foregroundColor(Theme.muted).padding(.horizontal, 4).padding(.bottom, 2)

                // 本机已删除
                sectionHeader("本机已删除 · \(store.trash.count)", allIds: localIds, selected: localSel.count) {
                    localSel = localSel.count == localIds.count ? [] : localIds
                }
                if store.trash.isEmpty {
                    emptyText("本机没有可恢复的事件")
                } else {
                    TrashCard {
                        ForEach(store.trash) { item in
                            Button(action: { toggle(&localSel, item.id) }) {
                                HStack(spacing: 7) {
                                    checkMark(localSel.contains(item.id))
                                    Text(item.icon ?? "📌").font(.system(size: 16))
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(item.title).font(.system(size: 13, weight: .medium))
                                        // 两个时间直接相连，不再用「 · 」留出空隙
                                        Text("\(item.date.map { DateUtils.formatCN($0) } ?? "—")·\(deletedTime(item.deletedAt))")
                                            .font(.system(size: 10)).foregroundColor(Theme.muted)
                                    }
                                    Spacer()
                                }
                                .padding(.vertical, 3)
                                .contentShape(Rectangle())
                            }.buttonStyle(.plain)
                        }
                        HStack(spacing: 8) {
                            PrimaryButton(title: "恢复选中（\(localSel.count)）", disabled: localSel.isEmpty) {
                                Task {
                                    let n = await store.restoreTrash(ids: localSel)
                                    localSel = []; store.show("已恢复 \(n) 条事件")
                                }
                            }
                            PrimaryButton(title: "彻底删除", danger: true, disabled: localSel.isEmpty) {
                                store.purgeLocalTrash(ids: localSel); localSel = []; store.show("已从回收站彻底移除")
                            }
                        }
                        .padding(.top, 4)
                    }
                }

                // 云端已删除
                sectionHeader("云端已删除 · \(store.loadingRemoteTrash ? "读取中…" : String(store.remoteTrash.count))",
                              allIds: remoteIds, selected: remoteSel.count) {
                    remoteSel = remoteSel.count == remoteIds.count ? [] : remoteIds
                }
                if store.remoteTrash.isEmpty && !store.loadingRemoteTrash {
                    emptyText("云端没有已删除的记录（未配置 CouchDB 时为空）")
                } else {
                    TrashCard {
                        ForEach(store.remoteTrash.indices, id: \.self) { idx in
                            let item = store.remoteTrash[idx]
                            let id = (item["id"] as? String) ?? ""
                            let detail = store.remoteDetails[id]
                            let open = expanded == id
                            let expired = expiredIds.contains(id)
                            VStack(alignment: .leading, spacing: 1) {
                                HStack(spacing: 7) {
                                    Button(action: { toggle(&remoteSel, id) }) { checkMark(remoteSel.contains(id)) }
                                    Button(action: {
                                        expanded = open ? nil : id
                                        if !open { Task { await store.detailFor(id) } }
                                    }) {
                                        HStack(spacing: 7) {
                                            Text(detail?["icon"] as? String ?? "☁️").font(.system(size: 16))
                                            VStack(alignment: .leading, spacing: 1) {
                                                Text(detail?["title"] as? String ?? "云端记录").font(.system(size: 13, weight: .medium))
                                                Text(deletedTime((item["deletedAt"] as? NSNumber)?.int64Value) + (expired ? "·已超过 6 个月" : ""))
                                                    .font(.system(size: 10)).foregroundColor(Theme.muted)
                                            }
                                            Spacer()
                                            Image(systemName: "chevron.down").rotationEffect(.degrees(open ? 180 : 0)).font(.system(size: 13))
                                        }.contentShape(Rectangle())
                                    }.buttonStyle(.plain)
                                }
                                .padding(.vertical, 3)
                                if open {
                                    VStack(alignment: .leading, spacing: 6) {
                                        if let d = detail {
                                            if let err = d["error"] as? String {
                                                Text("⚠️ \(err)").font(.system(size: 12)).foregroundColor(Theme.muted)
                                            } else {
                                                detailGrid(d, id: id)
                                                HStack(spacing: 8) {
                                                    PrimaryButton(title: "恢复此条") {
                                                        Task {
                                                            let r = await store.restoreRemote(ids: [id])
                                                            store.show("已恢复 \(r.restored) 条")
                                                        }
                                                    }
                                                    PrimaryButton(title: "永久清除", danger: true) { confirmPurge = id }
                                                }
                                            }
                                        } else {
                                            Text("正在从云端旧版本读取事件内容…").font(.system(size: 12)).foregroundColor(Theme.muted)
                                        }
                                        if confirmPurge == id { confirmBar(ids: [id]) }
                                    }
                                    // 展开内容不再套独立色块，直接融入卡片
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.leading, 26).padding(.bottom, 4)
                                }
                            }
                        }
                        HStack(spacing: 8) {
                            PrimaryButton(title: "恢复选中（\(remoteSel.count)）", disabled: remoteSel.isEmpty) {
                                Task {
                                    let r = await store.restoreRemote(ids: remoteSel)
                                    remoteSel = []
                                    store.show("已恢复 \(r.restored) 条")
                                }
                            }
                            PrimaryButton(title: "永久清除选中（\(remoteSel.count)）", danger: true, disabled: remoteSel.isEmpty) {
                                confirmPurge = "selected"
                            }
                        }
                        .padding(.top, 4)
                        if !expiredIds.isEmpty {
                            HStack {
                                Text("有 \(expiredIds.count) 条云端记录已超过 6 个月保留期")
                                    .font(.system(size: 12)).foregroundColor(Theme.accent)
                                Spacer()
                                Button("清理过期项") { confirmPurge = "expired" }
                                    .font(.system(size: 12)).foregroundColor(Theme.accent)
                            }
                            .padding(.top, 6)
                        }
                        if confirmPurge == "selected" { confirmBar(ids: remoteSel) }
                        if confirmPurge == "expired" { confirmBar(ids: expiredIds) }
                    }
                }
            }
            .padding(.horizontal, 14).padding(.bottom, 30)
        }
        .onAppear { Task { await store.refreshRemoteTrash() } }
    }

    private func toggle(_ sel: inout [String], _ id: String) {
        if sel.contains(id) { sel.removeAll { $0 == id } } else { sel.append(id) }
    }

    /// 分区标题 + 全选/取消全选，避免逐条手动勾选
    @ViewBuilder private func sectionHeader(_ title: String, allIds: [String], selected: Int, toggleAll: @escaping () -> Void) -> some View {
        HStack(spacing: 8) {
            Text(title).font(.system(size: 13, weight: .semibold)).foregroundColor(Theme.muted)
            Spacer()
            if !allIds.isEmpty {
                Button(action: toggleAll) {
                    Text(selected == allIds.count ? "取消全选" : "全选")
                        .font(.system(size: 12, weight: .medium)).foregroundColor(Theme.accent)
                }
            }
        }
        .padding(.horizontal, 4).padding(.top, 8).padding(.bottom, 2)
    }

    @ViewBuilder private func checkMark(_ on: Bool) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6).stroke(on ? Theme.accent : Color(hex: "#d5cfc4"), lineWidth: 1.5)
                .frame(width: 18, height: 18)
            if on { Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundColor(.white) }
        }.background(on ? Theme.accent : Color.clear).clipShape(RoundedRectangle(cornerRadius: 6))
    }

    @ViewBuilder private func emptyText(_ t: String) -> some View {
        Text(t).font(.system(size: 13)).foregroundColor(Theme.muted).frame(maxWidth: .infinity)
            .padding(16).background(Color(uiColor: .secondarySystemBackground)).clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private func deletedTime(_ at: Int64?) -> String {
        guard let at = at else { return "删除时间未知（旧版未记录）" }
        return Self.timeFormatter.string(from: Date(timeIntervalSince1970: Double(at) / 1000))
    }

    @ViewBuilder private func detailGrid(_ d: [String: Any], id: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            detailRow("标题", d["title"] as? String ?? "（无标题）")
            detailRow("日期", d["date"].map { DateUtils.formatCN($0 as? String ?? "") } ?? "—")
            detailRow("备注", d["note"] as? String ?? "—")
            detailRow("文档 ID", id)
        }
    }

    @ViewBuilder private func detailRow(_ k: String, _ v: String) -> some View {
        HStack(alignment: .top) {
            Text(k).font(.system(size: 11)).foregroundColor(Theme.muted).frame(width: 56, alignment: .leading)
            Text(v).font(.system(size: 12)).lineLimit(2)
            Spacer()
        }
    }

    @ViewBuilder private func confirmBar(ids: [String]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("将永久清除 \(ids.count) 条云端记录，无法恢复。").font(.system(size: 12))
            HStack(spacing: 8) {
                PrimaryButton(title: "确认清除", danger: true) {
                    Task {
                        let r = await store.purgeRemote(ids: ids)
                        confirmPurge = nil
                        store.show(r.error ?? "已永久清除 \(r.purged) 条（不可恢复）")
                    }
                }
                PrimaryButton(title: "取消") { confirmPurge = nil }
            }
        }
        .padding(10).background(Color(hex: "#faece8")).clipShape(RoundedRectangle(cornerRadius: 10))
    }
}

/// 回收站专用紧凑卡片：内边距更小，配合无分割线布局
private struct TrashCard<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        content.padding(6)
            .background(Color(uiColor: .secondarySystemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

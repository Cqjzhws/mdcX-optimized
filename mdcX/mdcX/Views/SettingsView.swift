//
//  SettingsView.swift
//  mdcX Max
//
//  2.3.0 - 主题色 / 动画速度 / 备份与日志开关 / 关于
//

import SwiftUI
import UIKit

struct SettingsView: View {
    @ObservedObject private var settings = AppSettings.shared
    @ObservedObject private var license = LicenseManager.shared
    let logStore: LogStore
    @State private var showResetConfirm = false
    @State private var codeInput = ""
    @State private var codeMessage: String? = nil
    @State private var showQR = false

    var body: some View {
        List {
            // MARK: 主题
            Section {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(Array(AppTheme.all.enumerated()), id: \.element.id) { idx, theme in
                            Button {
                                withAnimation(.easeOut(duration: 0.15)) {
                                    settings.themeIndex = idx
                                }
                            } label: {
                                VStack(spacing: 7) {
                                    ZStack {
                                        Circle()
                                            .fill(theme.gradient)
                                            .frame(width: 46, height: 46)
                                        if settings.themeIndex == idx {
                                            Image(systemName: "checkmark")
                                                .font(.system(size: 16, weight: .black))
                                                .foregroundColor(.white)
                                        }
                                    }
                                    .shadow(color: theme.glow.opacity(settings.themeIndex == idx ? 0.55 : 0),
                                            radius: 8, y: 3)
                                    Text(theme.displayName)
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .foregroundColor(settings.themeIndex == idx ? .white : .white.opacity(0.45))
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 6)
                }
                .listRowBackground(Color.white.opacity(0.045))
            } header: { header("主题强调色", icon: "paintpalette.fill") }

            // MARK: 授权与联系
            Section {
                HStack {
                    Text("授权状态")
                    Spacer()
                    Text(license.activated
                         ? "已激活"
                         : (license.isLocked
                            ? "试用已结束"
                            : "试用剩余 \(license.remainingDays) 天"))
                        .foregroundColor(license.activated
                                         ? Color(red: 0.45, green: 0.85, blue: 0.65)
                                         : .white.opacity(0.55))
                }
                .listRowBackground(Color.white.opacity(0.045))

                if !license.activated {
                    HStack {
                        Text("设备码")
                        Spacer()
                        Text(license.deviceCode)
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            .foregroundColor(.white.opacity(0.55))
                        Button {
                            UIPasteboard.general.string = license.deviceCode
                        } label: { Image(systemName: "doc.on.doc") }
                        .buttonStyle(.plain)
                    }
                    .listRowBackground(Color.white.opacity(0.045))

                    // v2.6.2：试用期内也能直接激活，不必等到期被锁
                    HStack(spacing: 10) {
                        TextField("输入激活码 XXXX-XXXX", text: $codeInput)
                            .font(.system(size: 13, weight: .semibold, design: .monospaced))
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()
                        Button("激活") {
                            if license.activate(with: codeInput) {
                                codeMessage = "激活成功，已解锁全部功能"
                                UINotificationFeedbackGenerator().notificationOccurred(.success)
                            } else {
                                codeMessage = "激活码不正确，请核对设备码后重试"
                                UINotificationFeedbackGenerator().notificationOccurred(.error)
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        .disabled(codeInput.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                    .listRowBackground(Color.white.opacity(0.045))

                    if let m = codeMessage {
                        Text(m)
                            .font(.system(size: 12))
                            .foregroundColor(m.hasPrefix("激活成功")
                                             ? Color(red: 0.45, green: 0.85, blue: 0.65)
                                             : .orange)
                            .listRowBackground(Color.white.opacity(0.045))
                    }

                    if let p = Bundle.main.path(forResource: "OwnerQR", ofType: "jpg"),
                       let ui = UIImage(contentsOfFile: p) {
                        VStack(spacing: 8) {
                            Text("扫码联系我，凭设备码换激活码（点图放大）")
                                .font(.system(size: 12))
                                .foregroundColor(.white.opacity(0.45))
                            Image(uiImage: ui)
                                .resizable()
                                .interpolation(.none)
                                .scaledToFit()
                                .frame(width: 280, height: 280)
                                .padding(10)
                                .background(Color.white)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .onTapGesture { showQR = true }
                        }
                        .frame(maxWidth: .infinity)
                        .listRowBackground(Color.white.opacity(0.045))
                    }
                }
            } header: { header("授权与联系", icon: "key.fill") }

            // MARK: 动画速度
            Section {
                Picker("界面动画速度", selection: Binding(
                    get: { settings.animationSpeed.rawValue },
                    set: { settings.animationSpeed = AnimSpeed(rawValue: $0) ?? .fast }
                )) {
                    ForEach(AnimSpeed.allCases, id: \.rawValue) { s in
                        Text(s.displayName).tag(s.rawValue)
                    }
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.white.opacity(0.045))
            } header: { header("响应速度", icon: "speedometer") } footer: {
                Text("极速档下页面切换不做过渡，按钮反馈几乎瞬时；快速/柔和档依次更顺滑。系统开启「减弱动态效果」时自动按极速处理。")
                    .font(.system(size: 11))
                    .foregroundColor(.white.opacity(0.4))
            }

            // MARK: 行为开关
            Section {
                toggleRow(title: "应用前自动备份原文件",
                          icon: "archivebox.fill", tint: .yellow,
                          isOn: Binding(get: { settings.autoBackupEnabled },
                                        set: { settings.autoBackupEnabled = $0 }))
                toggleRow(title: "详细利用日志（NSLog）",
                          icon: "ladybug.fill", tint: .red,
                          isOn: Binding(get: { settings.verboseLogEnabled },
                                        set: { settings.verboseLogEnabled = $0 }))
                toggleRow(title: "日志自动滚动到底部",
                          icon: "arrow.down.circle.fill", tint: .teal,
                          isOn: Binding(get: { settings.autoScrollLog },
                                        set: { settings.autoScrollLog = $0 }))
            } header: { header("行为", icon: "switch.2") }
              .listRowBackground(Color.white.opacity(0.045))

            // MARK: 数据
            Section {
                Button(role: .destructive) {
                    showResetConfirm = true
                } label: {
                    Label("清除收藏与应用记录", systemImage: "star.slash.fill")
                }
                .listRowBackground(Color.white.opacity(0.045))
            } header: { header("数据", icon: "tray.full.fill") }

            // MARK: 关于
            Section {
                InfoRow(icon: "app.fill", tint: settings.theme.primary, title: "版本", value: versionText, monospaced: true)
                InfoRow(icon: "hammer.fill", tint: .indigo, title: "构建通道", value: "macOS CI · Xcode")
                InfoRow(icon: "function", tint: .teal, title: "核心库", value: "mdcXCore.dylib arm64", monospaced: true)
                VStack(alignment: .leading, spacing: 5) {
                    Text("说明")
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundColor(.white.opacity(0.75))
                    Text("mdcX Max 基于 MacDirtyCow（CVE-2022-46689）研究成果，用于 iOS 视觉与声音素材的本地定制。文件清零仅适用于 iOS 14.0–16.1.2；分辨率模块依赖 TrollStore root，在更高版本仍可用。请在备用设备上使用。")
                        .font(.system(size: 11.5))
                        .foregroundColor(.white.opacity(0.5))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 4)
                .listRowBackground(Color.white.opacity(0.045))
            } header: { header("关于", icon: "info.circle.fill") }
        }
        .listStyle(.insetGrouped)
        .background(Color(red: 0.027, green: 0.027, blue: 0.045).ignoresSafeArea())
        .navigationTitle("设置")
        .alert("确认清除", isPresented: $showResetConfirm) {
            Button("取消", role: .cancel) {}
            Button("清除", role: .destructive) {
                settings.favorites = []
                settings.clearAppliedHistory()
                logStore.append("已清除收藏与应用记录", level: .success)
            }
        } message: {
            Text("将清空收藏列表与「上次已应用」标记，不影响已备份的系统文件。")
        }
        .fullScreenCover(isPresented: $showQR) {
            ZStack {
                Color.black.ignoresSafeArea()
                if let p = Bundle.main.path(forResource: "OwnerQR", ofType: "jpg"),
                   let ui = UIImage(contentsOfFile: p) {
                    Image(uiImage: ui)
                        .resizable()
                        .interpolation(.none)
                        .scaledToFit()
                        .padding(20)
                }
                VStack {
                    Spacer()
                    Text("点按任意位置关闭")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white.opacity(0.6))
                        .padding(.bottom, 40)
                }
            }
            .onTapGesture { showQR = false }
        }
    }

    /// 从包内读取，不再手写版本号（手写的那串早晚会和工程设置对不上）
    private var versionText: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "—"
        let build = info?["CFBundleVersion"] as? String ?? "—"
        return "\(short) (\(build))"
    }

    private func header(_ title: String, icon: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 11)).foregroundColor(settings.theme.primary)
            Text(title)
                .font(.system(size: 12.5, weight: .bold, design: .rounded))
                .foregroundColor(.white.opacity(0.6))
        }
    }

    private func toggleRow(title: String, icon: String, tint: Color, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 11) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous).fill(tint.opacity(0.2))
                Image(systemName: icon).font(.system(size: 12, weight: .bold)).foregroundColor(tint)
            }
            .frame(width: 30, height: 30)
            Toggle(title, isOn: isOn)
                .font(.system(size: 13.5))
                .foregroundColor(.white.opacity(0.85))
                .tint(settings.theme.primary)
        }
    }
}

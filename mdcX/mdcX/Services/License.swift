//
//  License.swift
//  mdcX Max
//
//  试用期 + 设备绑定激活码 + 到期锁定。
//
//  设计取舍：
//  · 激活码不是固定密码，而是「设备码 + 内置密钥」的 HMAC 摘要前 8 位，
//    外观随机（如 7F3A-C21B），每台设备不同，复制到别的机器无效。
//  · 试用起始时间取「首次启动」与「上次记录」的较小值，防止改系统时间续命；
//    同时在 Documents 留一份隐藏副本，删 App 重装后仍能识别旧试用。
//  · 到期后不是只弹一次窗，而是直接盖一层全屏锁，任何设置动作都进不去。
//

import SwiftUI
import UIKit
import CryptoKit

final class LicenseManager: ObservableObject {
    static let shared = LicenseManager()

    /// 试用天数：改这里即可（当前 7 天）
    let trialDays = 7

    /// 内置密钥。发给用户的工具用同一个密钥算码，泄露即失效，建议只在私下发放。
    private let secret = "MDCX-MAX-2.4.6-TRIAL-KEY-9F1C7D"

    private let kInstall = "mx.license.install"
    private let kCode    = "mx.license.code"
    private let kBackup  = "mx.license.backup.install"

    @Published private(set) var activated: Bool = false
    @Published private(set) var installDate: Date = Date()

    private init() {
        activated = !(UserDefaults.standard.string(forKey: kCode) ?? "").isEmpty
        installDate = LicenseManager.loadInstallDate()
        if activated == false && UserDefaults.standard.object(forKey: kInstall) == nil {
            // 首次启动：落两个时间戳（UserDefaults + 文件副本）
            let now = Date()
            UserDefaults.standard.set(now.timeIntervalSince1970, forKey: kInstall)
            LicenseManager.writeBackup(now)
            installDate = now
        }
    }

    // MARK: - 时间

    private static var backupPath: String {
        let d = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return d.appendingPathComponent(".mx_install").path
    }

    private static func writeBackup(_ date: Date) {
        try? "\(date.timeIntervalSince1970)".write(toFile: backupPath, atomically: true, encoding: .utf8)
    }

    private static func loadInstallDate() -> Date {
        var stamps: [Double] = []
        if let v = UserDefaults.standard.object(forKey: "mx.license.install") as? Double { stamps.append(v) }
        if let s = try? String(contentsOfFile: backupPath, encoding: .utf8), let v = Double(s) { stamps.append(v) }
        // 取最小值：改时间往后跳不了，往前跳会立刻到期（宁可误锁，不可白嫖）
        let minStamp = stamps.min() ?? Date().timeIntervalSince1970
        let d = Date(timeIntervalSince1970: minStamp)
        if stamps.isEmpty { LicenseManager.writeBackup(d) }
        return d
    }

    var expireDate: Date { installDate.addingTimeInterval(Double(trialDays) * 86400) }

    /// 剩余天数，向上取整；已激活返回 Int.max
    var remainingDays: Int {
        if activated { return Int.max }
        let sec = expireDate.timeIntervalSinceNow
        if sec <= 0 { return 0 }
        return Int(ceil(sec / 86400.0))
    }

    var isLocked: Bool { !activated && remainingDays <= 0 }

    // MARK: - 设备码 / 激活码

    /// 设备码：MX-XXXX-XXXX，发给作者换取激活码
    var deviceCode: String {
        let idfv = UIDevice.current.identifierForVendor?.uuidString ?? "no-idfv"
        let bid = Bundle.main.bundleIdentifier ?? "com.mdcx.max"
        let digest = SHA256.hash(data: Data((idfv + "|" + bid).utf8))
        let hex = digest.map { String(format: "%02X", $0) }.joined()
        let a = String(hex.prefix(4)), b = String(hex.dropFirst(4).prefix(4))
        return "MX-\(a)-\(b)"
    }

    /// 由设备码推导出的激活码（作者侧同一算法生成）
    var expectedCode: String {
        let key = SymmetricKey(data: Data(secret.utf8))
        let mac = HMAC<SHA256>.authenticationCode(for: Data(deviceCode.utf8), using: key)
        let hex = mac.map { String(format: "%02X", $0) }.joined()
        return "\(hex.prefix(4))-\(hex.dropFirst(4).prefix(4))"
    }

    @discardableResult
    func activate(with input: String) -> Bool {
        let norm = input.uppercased()
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "-", with: "")
        let target = expectedCode.replacingOccurrences(of: "-", with: "")
        guard norm == target, !norm.isEmpty else { return false }
        UserDefaults.standard.set(expectedCode, forKey: kCode)
        activated = true
        objectWillChange.send()
        return true
    }

    func refresh() { objectWillChange.send() }
}

// MARK: - 到期全屏锁

struct LicenseLockView: View {
    @ObservedObject var license = LicenseManager.shared
    @State private var input = ""
    @State private var showQR = false
    @State private var shake = false
    @State private var copied = false

    private var qrImage: UIImage? {
        guard let p = Bundle.main.path(forResource: "OwnerQR", ofType: "jpg") else { return nil }
        return UIImage(contentsOfFile: p)
    }

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.03, green: 0.05, blue: 0.09),
                                    Color(red: 0.06, green: 0.10, blue: 0.14)],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 22) {
                    Image(systemName: "lock.shield.fill")
                        .font(.system(size: 54, weight: .bold))
                        .foregroundColor(Color(red: 0.55, green: 0.86, blue: 0.72))
                        .padding(.top, 60)

                    Text("试用已结束")
                        .font(.system(size: 30, weight: .heavy))
                        .foregroundColor(.white)

                    Text("试用期 \(license.trialDays) 天已用完。激活后可继续使用全部功能。")
                        .font(.system(size: 14))
                        .foregroundColor(.white.opacity(0.55))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)

                    // 设备码
                    VStack(spacing: 10) {
                        Text("设备码")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.white.opacity(0.45))
                        Text(license.deviceCode)
                            .font(.system(size: 22, weight: .bold, design: .monospaced))
                            .foregroundColor(.white)
                        Button {
                            UIPasteboard.general.string = license.deviceCode
                            copied = true
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { copied = false }
                        } label: {
                            Label(copied ? "已复制" : "复制设备码",
                                  systemImage: copied ? "checkmark.circle.fill" : "doc.on.doc")
                                .font(.system(size: 13, weight: .semibold))
                        }
                        .buttonStyle(.bordered)
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity)
                    .background(Color.white.opacity(0.06))
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .padding(.horizontal, 24)

                    // 激活码输入
                    VStack(spacing: 12) {
                        TextField("输入激活码，如 7F3A-C21B", text: $input)
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()
                            .multilineTextAlignment(.center)
                            .font(.system(size: 16, weight: .semibold, design: .monospaced))
                            .padding(.vertical, 13)
                            .background(Color.white.opacity(0.08))
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .modifier(ShakeEffect(animatableData: CGFloat(shake ? 1 : 0)))

                        Button {
                            if license.activate(with: input) {
                                UINotificationFeedbackGenerator().notificationOccurred(.success)
                            } else {
                                UINotificationFeedbackGenerator().notificationOccurred(.error)
                                withAnimation(.default) { shake.toggle() }
                            }
                        } label: {
                            Text("激 活")
                                .font(.system(size: 16, weight: .bold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 13)
                                .background(Color(red: 0.42, green: 0.82, blue: 0.62))
                                .foregroundColor(Color(red: 0.03, green: 0.09, blue: 0.07))
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                    }
                    .padding(.horizontal, 24)

                    // 联系我 + 二维码
                    VStack(spacing: 14) {
                        Text("没有激活码？扫码联系我")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.white.opacity(0.6))
                        if let qr = qrImage {
                            Image(uiImage: qr)
                                .resizable()
                                .interpolation(.none)
                                .scaledToFit()
                                .frame(width: 280, height: 280)
                                .padding(12)
                                .background(Color.white)
                                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                                .onTapGesture { showQR = true }
                        } else {
                            Text("二维码资源缺失（OwnerQR.jpg）")
                                .font(.system(size: 12))
                                .foregroundColor(.orange)
                        }
                        Text("把上面的设备码发给我，我会回你一串激活码。")
                            .font(.system(size: 12))
                            .foregroundColor(.white.opacity(0.4))
                            .multilineTextAlignment(.center)
                    }
                    .padding(.bottom, 60)
                }
            }
        }
        .fullScreenCover(isPresented: $showQR) {
            ZStack {
                Color.black.ignoresSafeArea()
                if let qr = qrImage {
                    Image(uiImage: qr)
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
}

// 简单的左右抖动反馈，密码错误时给出体感
struct ShakeEffect: GeometryEffect {
    var animatableData: CGFloat
    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 10 * sin(animatableData * .pi * 6), y: 0))
    }
}

// MARK: - 全局闸门

struct LicenseGateView<Content: View>: View {
    @ObservedObject private var license = LicenseManager.shared
    @Environment(\.scenePhase) private var scenePhase
    private let content: () -> Content

    init(@ViewBuilder content: @escaping () -> Content) {
        self.content = content
    }

    var body: some View {
        Group {
            if license.isLocked {
                LicenseLockView()
            } else {
                content()
            }
        }
        .onChange(of: scenePhase) { _ in license.refresh() }
    }
}

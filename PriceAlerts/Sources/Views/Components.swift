import SwiftUI

/// 币种徽标：不请求网络，用符号首字母 + 稳定颜色生成
struct CoinBadge: View {
    let symbol: String
    var size: CGFloat = 34

    private var letters: String {
        let s = symbol.uppercased()
        return String(s.prefix(s.count <= 3 ? 3 : 3))
    }

    private var color: Color {
        let palette: [Color] = [
            Color(red: 0.97, green: 0.62, blue: 0.11),   // 橙
            Color(red: 0.36, green: 0.62, blue: 0.98),   // 蓝
            Color(red: 0.42, green: 0.78, blue: 0.52),   // 绿
            Color(red: 0.86, green: 0.42, blue: 0.62),   // 粉
            Color(red: 0.62, green: 0.52, blue: 0.96),   // 紫
            Color(red: 0.24, green: 0.76, blue: 0.78),   // 青
            Color(red: 0.95, green: 0.52, blue: 0.42),   // 珊瑚
        ]
        var hash: UInt64 = 5381
        for byte in symbol.uppercased().utf8 {
            hash = (hash &* 33) &+ UInt64(byte)
        }
        return palette[Int(hash % UInt64(palette.count))]
    }

    var body: some View {
        Circle()
            .fill(color.opacity(0.18))
            .overlay(
                Text(letters)
                    .font(.system(size: size * 0.32, weight: .semibold, design: .rounded))
                    .foregroundStyle(color)
            )
            .frame(width: size, height: size)
    }
}

import SwiftUI
import Charts

struct BodyMassHistoryView: View {
    @StateObject private var journey = TrainingJourneyStore()
    @State private var kilograms = ""
    @State private var date = Date()
    @State private var saved = false

    var body: some View {
        List {
            Section("手动记录 · 可随时删除") {
                DatePicker("日期", selection: $date, in: ...Date(), displayedComponents: .date)
                HStack {
                    TextField("体重", text: $kilograms).keyboardType(.decimalPad).accessibilityLabel("体重公斤数")
                    Text("kg")
                }
                Button("保存当天体重") {
                    journey.reload()
                    guard let value = Double(kilograms.replacingOccurrences(of: ",", with: ".")) else {
                        journey.error = "请输入有效体重。"
                        return
                    }
                    if journey.recordBodyMass(value, date: date) { kilograms = ""; saved = true }
                }.disabled(!journey.canEdit)
                if saved { Text("当天记录已保存，再次保存同一天会更新该记录。").font(.caption).foregroundColor(.secondary) }
            }
            Section("记录趋势") {
                if journey.state.bodyMass.count >= 2 {
                    Chart(journey.state.bodyMass) { entry in
                        LineMark(x: .value("日期", entry.date), y: .value("kg", entry.kilograms))
                            .foregroundStyle(Theme.Colors.accent)
                        PointMark(x: .value("日期", entry.date), y: .value("kg", entry.kilograms))
                            .foregroundStyle(Theme.Colors.accent)
                    }.frame(height: 180)
                } else { Text("记录至少两天后显示趋势。不记录体重也可以完整使用训练功能。") }
                Text("体重变化不等于脂肪或肌肉变化，不用于计算执行分。这里的手动记录不会写入Apple健康。")
                    .font(.caption).foregroundColor(.secondary)
            }
            Section("全部记录 · 左滑删除") {
                ForEach(journey.state.bodyMass.reversed()) { entry in
                    HStack {
                        Text(entry.date.formatted(date: .abbreviated, time: .omitted))
                        Spacer()
                        Text(String(format: "%.1f kg", entry.kilograms)).monospacedDigit()
                    }
                    .swipeActions {
                        Button("删除", role: .destructive) {
                            journey.reload()
                            _ = journey.deleteBodyMass([entry.id])
                        }
                    }
                }
            }
            if let error = journey.error { Text(error).foregroundColor(Theme.Colors.error) }
            if !journey.canEdit { Button("重新读取") { journey.reload() } }
        }
        .scrollContentBackground(.hidden).background(Theme.Colors.background)
        .navigationTitle("体重记录").navigationBarTitleDisplayMode(.inline)
        .onAppear { journey.reload() }
    }
}

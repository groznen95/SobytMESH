import Foundation

/// Демонстрационный режим (данные вымышлены), как в Android-версии до входа.
enum DemoData {
    struct Bundle {
        let student: AppStore.Student
        let events: [EventItem]
        let homeworks: [HomeworkItem]
        let subjects: [SubjectMarks]
        let marks: [MarkByDate]
    }

    static func make() -> Bundle {
        let cal = Calendar(identifier: .iso8601)
        let monday = cal.dateInterval(of: .weekOfYear, for: Date())!.start
        let lessons: [(String, String, String, String?, String?)] = [
            ("Алгебра", "304", "№ 244 (а, б), № 248", "5*", "Петрова Анна Сергеевна"),
            ("Физика", "210", "Параграф 14, вопросы 1-5", nil, "Смирнов Олег Игоревич"),
            ("Русский язык", "412", "Упр. 118 по заданию", "4", "Иванова Мария Петровна"),
            ("Литература", "412", "Читать гл. 3-4", nil, "Иванова Мария Петровна"),
            ("История", "108", "§ 9, конспект", "5", "Кузнецов Павел Андреевич"),
            ("Английский язык", "215", "Workbook p. 34", nil, "Орлова Елена Викторовна"),
        ]
        let times = [("08:30", "09:15"), ("09:30", "10:15"), ("10:35", "11:20"), ("11:40", "12:25"), ("12:45", "13:30"), ("13:50", "14:35")]
        var events: [[String: Any]] = []
        var homeworks: [[String: Any]] = []
        var id: Int64 = 1000
        for dayOffset in 0..<6 {
            let day = MeshDate.day.string(from: cal.date(byAdding: .day, value: dayOffset, to: monday)!)
            for i in 0..<(dayOffset == 5 ? 3 : 6) {
                let l = lessons[(i + dayOffset) % lessons.count]
                id += 1
                let names = l.4!.split(separator: " ").map(String.init)
                var e: [String: Any] = [
                    "id": id, "source": "PLAN", "start_at": "\(day)T\(times[i].0):00+03:00", "finish_at": "\(day)T\(times[i].1):00+03:00",
                    "room_number": l.1, "subject_id": 10 + (i + dayOffset) % lessons.count, "subject_name": l.0,
                    "teacher": ["last_name": names[0], "first_name": names[1], "middle_name": names[2]],
                    "homework": ["descriptions": [l.2], "total_count": 1],
                    "lesson_theme": "Тема урока \(i + 1)",
                ]
                if let m = l.3 { e["marks"] = [["id": id, "value": m, "weight": 1, "is_point": false]] }
                events.append(e)
                homeworks.append([
                    "homework_entry_student_id": id, "subject_id": 10 + (i + dayOffset) % lessons.count,
                    "subject_name": l.0, "description": l.2, "date": day, "is_done": dayOffset < 1, "type": "OO",
                ])
            }
        }
        let subjectRows: [(String, String, String?)] = [
            ("Алгебра", "4.80", "5"), ("Физика", "4.25", nil), ("Русский язык", "4.00", nil),
            ("Литература", "4.50", nil), ("История", "5.00", "5"), ("Английский язык", "4.33", nil),
            ("Физическая культура", "", "3"), ("ОБЖ", "", "ОСВ"),
        ]
        func demoMark(_ idx: Int, _ k: Int) -> [String: Any] {
            let values = ["5", "4", "5", "3"]
            let date = Date().addingTimeInterval(Double(-k * 5 - idx) * 86400)
            return ["id": 5000 + idx * 10 + k, "value": values[(idx + k) % 4], "weight": k == 2 ? 2 : 1,
                    "date": MeshDate.day.string(from: date),
                    "control_form_name": k == 2 ? "Контрольная работа" : "Работа на уроке"]
        }
        let subjectsJSON: [[String: Any]] = subjectRows.enumerated().map { (idx, s) -> [String: Any] in
            let marks: [[String: Any]] = (0..<4).map { demoMark(idx, $0) }
            var p: [String: Any] = ["title": "1 четверть", "value": s.1, "marks": marks, "count": marks.count,
                                    "start": "1 сентября", "end": "23 октября"]
            if let f = s.2 { p["fixed_value"] = f }
            return ["subject_id": 10 + idx, "subject_name": s.0, "average": s.1, "periods": [p]]
        }
        let marks: [[String: Any]] = subjectsJSON.flatMap { s -> [[String: Any]] in
            let p = (s["periods"] as! [[String: Any]])[0]
            return (p["marks"] as! [[String: Any]]).map { m in
                var m = m; m["subject_name"] = s["subject_name"]; m["subject_id"] = s["subject_id"]; return m
            }
        }
        let dec = JSONDecoder(); dec.keyDecodingStrategy = .convertFromSnakeCase
        func decode<T: Decodable>(_ obj: Any, _ t: T.Type) -> T {
            try! dec.decode(T.self, from: JSONSerialization.data(withJSONObject: obj))
        }
        return Bundle(
            student: .init(studentId: 1, personGuid: "demo", firstName: "Алексей", lastName: "Смирнов",
                           className: "8-Б", schoolName: "ГБОУ Лицей № 1580"),
            events: decode(events, [EventItem].self),
            homeworks: decode(homeworks, [HomeworkItem].self),
            subjects: decode(subjectsJSON, [SubjectMarks].self),
            marks: decode(marks, [MarkByDate].self)
        )
    }
}

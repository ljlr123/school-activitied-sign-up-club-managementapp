import std.collection.*
import std.env.*
import std.net.*

// SQLite C API from Windows' winsqlite3.dll.
foreign func sqlite3_open_v2(filename: CString, ppDb: CPointer<CPointer<UInt8>>, flags: Int32,
    zVfs: CPointer<UInt8>): Int32
foreign func sqlite3_close(db: CPointer<UInt8>): Int32
foreign func sqlite3_errmsg(db: CPointer<UInt8>): CString
foreign func sqlite3_busy_timeout(db: CPointer<UInt8>, ms: Int32): Int32
foreign func sqlite3_prepare_v2(db: CPointer<UInt8>, zSql: CString, nByte: Int32,
    ppStmt: CPointer<CPointer<UInt8>>, pzTail: CPointer<CPointer<UInt8>>): Int32
foreign func sqlite3_step(stmt: CPointer<UInt8>): Int32
foreign func sqlite3_finalize(stmt: CPointer<UInt8>): Int32
foreign func sqlite3_column_text(stmt: CPointer<UInt8>, iCol: Int32): CString
foreign func sqlite3_column_int64(stmt: CPointer<UInt8>, iCol: Int32): Int64
foreign func sqlite3_last_insert_rowid(db: CPointer<UInt8>): Int64

foreign func time(tloc: CPointer<Int64>): Int64

class Outcome {
    let ok: Bool
    let code: String
    let message: String

    init(ok: Bool, code: String, message: String) {
        this.ok = ok
        this.code = code
        this.message = message
    }
}

func currentMillis(): Int64 {
    let seconds = unsafe { time(CPointer<Int64>()) }
    return seconds * 1000
}

func sqlText(value: String): String {
    return "'" + value.replace("'", "''") + "'"
}

func jsonString(value: String): String {
    var out = value.replace("\\", "\\\\")
    out = out.replace("\"", "\\\"")
    out = out.replace("\n", "\\n")
    out = out.replace("\r", "\\r")
    out = out.replace("\t", "\\t")
    return "\"" + out + "\""
}

func boolJson(value: Bool): String {
    if (value) {
        return "true"
    }
    return "false"
}

func parseIntSafe(text: String): Int64 {
    let bytes = text.trimAscii().toArray()
    if (bytes.size == 0) {
        return -1
    }
    var value: Int64 = 0
    for (b in bytes) {
        let digit = Int64(b)
        if (digit < 48 || digit > 57) {
            return -1
        }
        value = value * 10 + (digit - 48)
        if (value > 1000000) {
            return -1
        }
    }
    return value
}

func hexValue(b: UInt8): Int64 {
    let value = Int64(b)
    if (value >= 48 && value <= 57) {
        return value - 48
    }
    if (value >= 65 && value <= 70) {
        return value - 55
    }
    if (value >= 97 && value <= 102) {
        return value - 87
    }
    return -1
}

func percentDecode(encoded: String): String {
    let bytes = encoded.toArray()
    let out = ArrayList<UInt8>()
    var i: Int64 = 0
    while (i < bytes.size) {
        if (Int64(bytes[i]) == 37 && i + 2 < bytes.size) {
            let high = hexValue(bytes[i + 1])
            let low = hexValue(bytes[i + 2])
            if (high >= 0 && low >= 0) {
                out.add(UInt8(high * 16 + low))
                i += 3
                continue
            }
        }
        if (Int64(bytes[i]) == 43) {
            out.add(32)
        } else {
            out.add(bytes[i])
        }
        i += 1
    }
    return String.fromUtf8(out.toArray())
}

func queryValue(query: String, key: String): String {
    if (query.size == 0) {
        return ""
    }
    let pairs = query.split("&")
    for (pair in pairs) {
        let fields = pair.split("=")
        if (fields.size >= 2) {
            if (percentDecode(fields[0]) == key) {
                return percentDecode(fields[1])
            }
        }
    }
    return ""
}

func errorBody(code: String, message: String): String {
    return "{\"ok\":false,\"code\":" + jsonString(code) + ",\"message\":" + jsonString(message) + "}"
}

func actionBody(outcome: Outcome, snapshot: String): String {
    var body = "{\"ok\":" + boolJson(outcome.ok) + ",\"code\":" + jsonString(outcome.code) +
        ",\"message\":" + jsonString(outcome.message)
    if (outcome.ok && snapshot.size > 0) {
        body = body + ",\"snapshot\":" + snapshot
    }
    return body + "}"
}

func httpResponse(status: String, body: String): String {
    return "HTTP/1.1 " + status + "\r\nContent-Type: application/json; charset=utf-8\r\n" +
        "Content-Length: " + body.toArray().size.toString() + "\r\n" +
        "Connection: close\r\nCache-Control: no-store\r\nAccess-Control-Allow-Origin: *\r\n" +
        "Access-Control-Allow-Methods: GET, POST, OPTIONS\r\n" +
        "Access-Control-Allow-Headers: Content-Type\r\n\r\n" + body
}

class SqliteDb {
    let handle: CPointer<UInt8>

    init(path: String) {
        unsafe {
            let cPath = LibC.mallocCString(path)
            var db = CPointer<UInt8>()
            let rc = sqlite3_open_v2(cPath, inout db, 6, CPointer<UInt8>())
            LibC.free(cPath)
            if (rc != 0) {
                throw Exception("SQLite open failed: code " + rc.toString())
            }
            this.handle = db
            sqlite3_busy_timeout(db, 5000)
        }
    }

    func exec(sql: String): Unit {
        unsafe {
            let cSql = LibC.mallocCString(sql)
            var stmt = CPointer<UInt8>()
            let rc = sqlite3_prepare_v2(this.handle, cSql, -1, inout stmt, CPointer<CPointer<UInt8>>())
            LibC.free(cSql)
            if (rc != 0) {
                throw Exception("SQL prepare failed: " + sqlite3_errmsg(this.handle).toString() + " | " + sql)
            }
            let stepRc = sqlite3_step(stmt)
            if (stepRc != 100 && stepRc != 101) {
                let message = sqlite3_errmsg(this.handle).toString()
                sqlite3_finalize(stmt)
                throw Exception("SQL step failed: " + message + " | " + sql)
            }
            let finalRc = sqlite3_finalize(stmt)
            if (finalRc != 0) {
                throw Exception("SQL finalize failed")
            }
        }
    }

    func queryText(sql: String): String {
        unsafe {
            let cSql = LibC.mallocCString(sql)
            var stmt = CPointer<UInt8>()
            let rc = sqlite3_prepare_v2(this.handle, cSql, -1, inout stmt, CPointer<CPointer<UInt8>>())
            LibC.free(cSql)
            if (rc != 0) {
                throw Exception("SQL query prepare failed: " + sqlite3_errmsg(this.handle).toString() + " | " + sql)
            }
            var result: String = ""
            let stepRc = sqlite3_step(stmt)
            if (stepRc == 100) {
                let textPtr = sqlite3_column_text(stmt, 0)
                if (!textPtr.isNull()) {
                    result = textPtr.toString()
                }
            } else if (stepRc != 101) {
                let message = sqlite3_errmsg(this.handle).toString()
                sqlite3_finalize(stmt)
                throw Exception("SQL query step failed: " + message + " | " + sql)
            }
            sqlite3_finalize(stmt)
            return result
        }
    }

    func queryInt(sql: String): Int64 {
        unsafe {
            let cSql = LibC.mallocCString(sql)
            var stmt = CPointer<UInt8>()
            let rc = sqlite3_prepare_v2(this.handle, cSql, -1, inout stmt, CPointer<CPointer<UInt8>>())
            LibC.free(cSql)
            if (rc != 0) {
                throw Exception("SQL query prepare failed: " + sqlite3_errmsg(this.handle).toString() + " | " + sql)
            }
            var value: Int64 = 0
            let stepRc = sqlite3_step(stmt)
            if (stepRc == 100) {
                value = sqlite3_column_int64(stmt, 0)
            } else if (stepRc != 101) {
                let message = sqlite3_errmsg(this.handle).toString()
                sqlite3_finalize(stmt)
                throw Exception("SQL query step failed: " + message + " | " + sql)
            }
            sqlite3_finalize(stmt)
            return value
        }
    }

    func lastInsertRowId(): Int64 {
        return unsafe { sqlite3_last_insert_rowid(this.handle) }
    }
}

class CampusService {
    let db: SqliteDb

    init(dbPath: String) {
        this.db = SqliteDb(dbPath)
    }

    func bootstrap(): Unit {
        this.db.exec("PRAGMA foreign_keys = ON")
        this.ensureSchema()
        if (this.db.queryInt("SELECT COUNT(*) FROM users") == 0) {
            let outcome = this.resetDemo(currentMillis())
            if (!outcome.ok) {
                throw Exception(outcome.message)
            }
        }
    }

    func ensureSchema(): Unit {
        let statements: Array<String> = [
            "CREATE TABLE IF NOT EXISTS users (user_id TEXT PRIMARY KEY, name TEXT NOT NULL, student_id TEXT NOT NULL, role TEXT NOT NULL CHECK (role IN ('student','leader','admin')), college TEXT NOT NULL, club_id TEXT NOT NULL DEFAULT '')",
            "CREATE TABLE IF NOT EXISTS clubs (club_id TEXT PRIMARY KEY, name TEXT NOT NULL, intro TEXT NOT NULL, leader_id TEXT NOT NULL, accent TEXT NOT NULL)",
            "CREATE TABLE IF NOT EXISTS activities (activity_id INTEGER PRIMARY KEY AUTOINCREMENT, club_id TEXT NOT NULL REFERENCES clubs(club_id), title TEXT NOT NULL, summary TEXT NOT NULL DEFAULT '', location TEXT NOT NULL, start_at INTEGER NOT NULL, end_at INTEGER NOT NULL, sign_start_at INTEGER NOT NULL, sign_end_at INTEGER NOT NULL, capacity INTEGER NOT NULL CHECK (capacity BETWEEN 1 AND 500), state TEXT NOT NULL CHECK (state IN ('draft','open','offline')), tag TEXT NOT NULL, created_at INTEGER NOT NULL)",
            "CREATE TABLE IF NOT EXISTS signups (signup_id INTEGER PRIMARY KEY AUTOINCREMENT, activity_id INTEGER NOT NULL REFERENCES activities(activity_id), user_id TEXT NOT NULL REFERENCES users(user_id), state TEXT NOT NULL CHECK (state IN ('active','cancelled')), created_at INTEGER NOT NULL, cancelled_at INTEGER NOT NULL DEFAULT 0, checked_in INTEGER NOT NULL DEFAULT 0 CHECK (checked_in IN (0,1)))",
            "CREATE UNIQUE INDEX IF NOT EXISTS uq_signup_active ON signups(activity_id, user_id) WHERE state = 'active'",
            "CREATE INDEX IF NOT EXISTS ix_signups_activity ON signups(activity_id, state)",
            "CREATE INDEX IF NOT EXISTS ix_activities_club ON activities(club_id)"
        ]
        for (statement in statements) {
            this.db.exec(statement)
        }
    }

    func addSeedUser(userId: String, name: String, studentId: String, role: String, college: String, clubId: String): Unit {
        this.db.exec("INSERT INTO users(user_id,name,student_id,role,college,club_id) VALUES(" +
            sqlText(userId) + "," + sqlText(name) + "," + sqlText(studentId) + "," + sqlText(role) + "," +
            sqlText(college) + "," + sqlText(clubId) + ")")
    }

    func addSeedClub(clubId: String, name: String, intro: String, leaderId: String, accent: String): Unit {
        this.db.exec("INSERT INTO clubs(club_id,name,intro,leader_id,accent) VALUES(" +
            sqlText(clubId) + "," + sqlText(name) + "," + sqlText(intro) + "," + sqlText(leaderId) + "," +
            sqlText(accent) + ")")
    }

    func addSeedActivity(clubId: String, title: String, summary: String, location: String, startAt: Int64,
        endAt: Int64, signStartAt: Int64, signEndAt: Int64, capacity: Int64, tag: String, createdAt: Int64): Unit {
        this.db.exec("INSERT INTO activities(club_id,title,summary,location,start_at,end_at,sign_start_at,sign_end_at,capacity,state,tag,created_at) VALUES(" +
            sqlText(clubId) + "," + sqlText(title) + "," + sqlText(summary) + "," + sqlText(location) + "," +
            startAt.toString() + "," + endAt.toString() + "," + signStartAt.toString() + "," + signEndAt.toString() + "," +
            capacity.toString() + ",'open'," + sqlText(tag) + "," + createdAt.toString() + ")")
    }

    func addSeedSignup(activityId: Int64, userId: String, createdAt: Int64): Unit {
        this.db.exec("INSERT INTO signups(activity_id,user_id,state,created_at,cancelled_at,checked_in) VALUES(" +
            activityId.toString() + "," + sqlText(userId) + ",'active'," + createdAt.toString() + ",0,0)")
    }

    func seedData(now: Int64): Unit {
        let hour: Int64 = 3600000
        let day: Int64 = 86400000
        let hour20: Int64 = 20 * hour
        let oldNames: Array<String> = [
            "陈晨", "林悦", "赵航", "周婧", "吴昊", "郑欣", "王梓涵", "冯浩",
            "蒋雨桐", "沈佳琪", "韩旭", "杨帆", "朱琳", "秦朗", "许诺", "何静",
            "吕一帆", "施雨", "张可", "孔明", "曹颖", "严冬", "华珊", "金铭",
            "魏然", "陶然", "姜楠", "戚可", "谢明", "邹雨", "潘越", "高远"
        ]

        this.addSeedUser("u_wang", "王同学", "20241001", "student", "计算机学院", "")
        this.addSeedUser("u_li", "李同学", "20241002", "leader", "计算机学院", "club_cs")
        this.addSeedUser("u_zhou", "周同学", "20241003", "leader", "设计学院", "club_photo")
        this.addSeedUser("u_zhao", "赵同学", "20241004", "leader", "外国语学院", "club_volunteer")
        this.addSeedUser("u_admin", "张老师", "T0001", "admin", "学生工作处", "")
        for (i in 0..oldNames.size) {
            var college = "人文学院"
            if (i % 2 == 0) {
                college = "计算机学院"
            }
            this.addSeedUser("seed_student_" + i.toString(), oldNames[i], (20241101 + i).toString(), "student", college, "")
        }

        this.addSeedClub("club_cs", "星火计算机协会", "用代码解决真实问题，让每一次灵感都被看见。", "u_li", "#2F6BFF")
        this.addSeedClub("club_photo", "光影摄影社", "在熟悉的校园里，重新发现光与影。", "u_zhou", "#F08A3C")
        this.addSeedClub("club_volunteer", "青年志愿者协会", "把时间花在值得的事情上，让善意发生。", "u_zhao", "#12A57A")

        // Insert order is deliberate: id 3 = 程序设计大赛, id 2 = 摄影展, id 1 = 迎新志愿。
        this.addSeedActivity("club_volunteer", "迎新志愿服务", "为新生搬运行李、指引报到路线。我们会提供志愿者马甲、饮用水和志愿服务时长证明。", "学生中心广场", now + 7 * day, now + 7 * day + 4 * hour, now + 2 * day, now + 5 * day, 40, "志愿服务", now - 6 * hour)
        this.addSeedActivity("club_photo", "秋日校园摄影展", "把校园里的秋色装进镜头。入选作品将在中心湖步道展出，也欢迎带着你的相机来现场交流。", "中心湖步道", now + 3 * day, now + 3 * day + 4 * hour, now - 12 * hour, now + day, 30, "文化艺术", now - day)
        this.addSeedActivity("club_cs", "程序设计大赛", "组队完成一道校园场景的算法题，在 2 小时内提交作品并现场答辩。不设语言限制，欢迎敢想敢写的你。", "图书馆报告厅", now + 4 * day, now + 4 * day + 2 * hour, now - day, now + 2 * day, 50, "校级竞赛", now - 2 * day)

        let programId = this.db.queryInt("SELECT activity_id FROM activities WHERE title = " + sqlText("程序设计大赛"))
        let photoId = this.db.queryInt("SELECT activity_id FROM activities WHERE title = " + sqlText("秋日校园摄影展"))

        for (i in 0..32) {
            this.addSeedSignup(programId, "seed_student_" + i.toString(), now - hour20 + i * 20 * 60000)
        }
        for (i in 0..24) {
            this.addSeedSignup(photoId, "seed_student_" + i.toString(), now - 10 * hour + i * 15 * 60000)
        }
    }

    func resetDemo(now: Int64): Outcome {
        this.db.exec("BEGIN IMMEDIATE")
        try {
            this.db.exec("DELETE FROM signups")
            this.db.exec("DELETE FROM activities")
            this.db.exec("DELETE FROM clubs")
            this.db.exec("DELETE FROM users")
            this.db.exec("DELETE FROM sqlite_sequence WHERE name IN ('signups','activities')")
            this.seedData(now)
            this.db.exec("COMMIT")
            return Outcome(true, "reset", "演示数据已重置")
        } catch (e: Exception) {
            try {
                this.db.exec("ROLLBACK")
            } catch (e2: Exception) {
                // Ignore a failed rollback while returning the original error below.
            }
            return Outcome(false, "reset_failed", "重置数据失败：" + e.message)
        }
    }

    func login(userId: String): Outcome {
        if (userId.size == 0) {
            return Outcome(false, "user_missing", "请选择体验账号")
        }
        let count = this.db.queryInt("SELECT COUNT(*) FROM users WHERE user_id = " + sqlText(userId))
        if (count == 0) {
            return Outcome(false, "user_missing", "这个演示账号不存在")
        }
        return Outcome(true, "logged_in", "登录成功")
    }

    func signup(userId: String, activityId: String, now: Int64): Outcome {
        this.db.exec("BEGIN IMMEDIATE")
        try {
            let role = this.db.queryText("SELECT role FROM users WHERE user_id = " + sqlText(userId))
            if (role.size == 0) {
                this.db.exec("ROLLBACK")
                return Outcome(false, "user_missing", "请先登录后再报名")
            }
            if (role != "student") {
                this.db.exec("ROLLBACK")
                return Outcome(false, "role_denied", "只有学生账号可以报名")
            }
            let key = sqlText(activityId)
            let activityCount = this.db.queryInt("SELECT COUNT(*) FROM activities WHERE 'act_' || activity_id = " + key)
            if (activityCount == 0) {
                this.db.exec("ROLLBACK")
                return Outcome(false, "activity_missing", "这个活动不存在")
            }
            let state = this.db.queryText("SELECT state FROM activities WHERE 'act_' || activity_id = " + key)
            if (state != "open") {
                this.db.exec("ROLLBACK")
                return Outcome(false, "not_open", "这个活动暂未开放报名")
            }
            let signStartAt = this.db.queryInt("SELECT sign_start_at FROM activities WHERE 'act_' || activity_id = " + key)
            if (now < signStartAt) {
                this.db.exec("ROLLBACK")
                return Outcome(false, "not_started", "报名还没开始，请稍后再来")
            }
            let signEndAt = this.db.queryInt("SELECT sign_end_at FROM activities WHERE 'act_' || activity_id = " + key)
            if (now > signEndAt) {
                this.db.exec("ROLLBACK")
                return Outcome(false, "closed", "报名已截止")
            }
            let startAt = this.db.queryInt("SELECT start_at FROM activities WHERE 'act_' || activity_id = " + key)
            if (now >= startAt) {
                this.db.exec("ROLLBACK")
                return Outcome(false, "ended", "活动已经开始，不能再报名")
            }
            let duplicate = this.db.queryInt("SELECT COUNT(*) FROM signups s JOIN activities a ON a.activity_id = s.activity_id WHERE 'act_' || a.activity_id = " + key + " AND s.user_id = " + sqlText(userId) + " AND s.state = 'active'")
            if (duplicate > 0) {
                this.db.exec("ROLLBACK")
                return Outcome(false, "duplicate", "你已经报名了这个活动")
            }
            let capacity = this.db.queryInt("SELECT capacity FROM activities WHERE 'act_' || activity_id = " + key)
            let active = this.db.queryInt("SELECT COUNT(*) FROM signups s JOIN activities a ON a.activity_id = s.activity_id WHERE 'act_' || a.activity_id = " + key + " AND s.state = 'active'")
            if (active >= capacity) {
                this.db.exec("ROLLBACK")
                return Outcome(false, "full", "名额已满，换一个活动试试吧")
            }
            this.db.exec("INSERT INTO signups(activity_id,user_id,state,created_at,cancelled_at,checked_in) SELECT activity_id, " + sqlText(userId) + ", 'active', " + now.toString() + ", 0, 0 FROM activities WHERE 'act_' || activity_id = " + key)
            this.db.exec("COMMIT")
            return Outcome(true, "signed", "报名成功，记得按时参加")
        } catch (e: Exception) {
            try {
                this.db.exec("ROLLBACK")
            } catch (e2: Exception) {
                // Ignore rollback errors and return the public error.
            }
            return Outcome(false, "internal_error", "服务内部错误，请稍后重试")
        }
    }

    func cancelSignup(userId: String, activityId: String, now: Int64): Outcome {
        this.db.exec("BEGIN IMMEDIATE")
        try {
            let userCount = this.db.queryInt("SELECT COUNT(*) FROM users WHERE user_id = " + sqlText(userId))
            if (userCount == 0) {
                this.db.exec("ROLLBACK")
                return Outcome(false, "user_missing", "请先登录后再操作")
            }
            let key = sqlText(activityId)
            let activityCount = this.db.queryInt("SELECT COUNT(*) FROM activities WHERE 'act_' || activity_id = " + key)
            if (activityCount == 0) {
                this.db.exec("ROLLBACK")
                return Outcome(false, "activity_missing", "这个活动不存在")
            }
            let signupId = this.db.queryInt("SELECT s.signup_id FROM signups s JOIN activities a ON a.activity_id = s.activity_id WHERE 'act_' || a.activity_id = " + key + " AND s.user_id = " + sqlText(userId) + " AND s.state = 'active' ORDER BY s.signup_id DESC LIMIT 1")
            if (signupId == 0) {
                this.db.exec("ROLLBACK")
                return Outcome(false, "not_signed", "你还没有报名这个活动")
            }
            let signEndAt = this.db.queryInt("SELECT sign_end_at FROM activities WHERE 'act_' || activity_id = " + key)
            if (now > signEndAt) {
                this.db.exec("ROLLBACK")
                return Outcome(false, "closed", "报名已截止，不能取消报名")
            }
            this.db.exec("UPDATE signups SET state = 'cancelled', cancelled_at = " + now.toString() + ", checked_in = 0 WHERE signup_id = " + signupId.toString())
            this.db.exec("COMMIT")
            return Outcome(true, "cancelled", "已取消报名，名额已返还")
        } catch (e: Exception) {
            try {
                this.db.exec("ROLLBACK")
            } catch (e2: Exception) {
                // Ignore rollback errors and return the public error.
            }
            return Outcome(false, "internal_error", "服务内部错误，请稍后重试")
        }
    }

    func publishActivity(userId: String, title: String, location: String, summary: String, capacity: Int64, now: Int64): Outcome {
        this.db.exec("BEGIN IMMEDIATE")
        try {
            let role = this.db.queryText("SELECT role FROM users WHERE user_id = " + sqlText(userId))
            if (role.size == 0) {
                this.db.exec("ROLLBACK")
                return Outcome(false, "user_missing", "请先登录后再发布")
            }
            if (role != "leader") {
                this.db.exec("ROLLBACK")
                return Outcome(false, "role_denied", "只有社团负责人可以发布活动")
            }
            let clubId = this.db.queryText("SELECT club_id FROM users WHERE user_id = " + sqlText(userId))
            let clubCount = this.db.queryInt("SELECT COUNT(*) FROM clubs WHERE club_id = " + sqlText(clubId))
            if (clubId.size == 0 || clubCount == 0) {
                this.db.exec("ROLLBACK")
                return Outcome(false, "club_missing", "社团负责人还没有绑定社团")
            }
            let cleanTitle = title.trimAscii()
            let cleanLocation = location.trimAscii()
            let cleanSummary = summary.trimAscii()
            if (cleanTitle.size == 0) {
                this.db.exec("ROLLBACK")
                return Outcome(false, "title_empty", "请填写活动名称")
            }
            if (cleanLocation.size == 0) {
                this.db.exec("ROLLBACK")
                return Outcome(false, "location_empty", "请填写活动地点")
            }
            if (capacity < 1 || capacity > 500) {
                this.db.exec("ROLLBACK")
                return Outcome(false, "capacity_invalid", "名额需要填写 1 到 500 的整数")
            }
            let day: Int64 = 86400000
            let startAt = now + 3 * day
            let endAt = startAt + 2 * 3600000
            let signEndAt = now + 2 * day
            var finalSummary = cleanSummary
            if (finalSummary.size == 0) {
                finalSummary = "活动详情稍后补充，记得先占一个名额。"
            }
            this.db.exec("INSERT INTO activities(club_id,title,summary,location,start_at,end_at,sign_start_at,sign_end_at,capacity,state,tag,created_at) VALUES(" +
                sqlText(clubId) + "," + sqlText(cleanTitle) + "," + sqlText(finalSummary) + "," + sqlText(cleanLocation) + "," +
                startAt.toString() + "," + endAt.toString() + "," + now.toString() + "," + signEndAt.toString() + "," +
                capacity.toString() + ",'open','新发布'," + now.toString() + ")")
            this.db.exec("COMMIT")
            return Outcome(true, "created", "活动已发布，现在可以开始报名")
        } catch (e: Exception) {
            try {
                this.db.exec("ROLLBACK")
            } catch (e2: Exception) {
                // Ignore rollback errors and return the public error.
            }
            return Outcome(false, "internal_error", "服务内部错误，请稍后重试")
        }
    }

    func userJson(userId: String): String {
        return this.db.queryText("SELECT json_object('id',user_id,'name',name,'studentId',student_id,'role',role,'college',college,'clubId',club_id) FROM users WHERE user_id = " + sqlText(userId))
    }

    func clubsJson(): String {
        return this.db.queryText("SELECT COALESCE(json_group_array(json_object('id',club_id,'name',name,'intro',intro,'leaderId',leader_id,'accent',accent)), '[]') FROM clubs")
    }

    func activitiesJson(userId: String): String {
        let uid = sqlText(userId)
        let sql = "SELECT COALESCE(json_group_array(json_object(" +
            "'id','act_' || a.activity_id," +
            "'clubId',a.club_id," +
            "'title',a.title," +
            "'summary',a.summary," +
            "'location',a.location," +
            "'startAt',a.start_at," +
            "'endAt',a.end_at," +
            "'signStartAt',a.sign_start_at," +
            "'signEndAt',a.sign_end_at," +
            "'capacity',a.capacity," +
            "'state',a.state," +
            "'tag',a.tag," +
            "'createdAt',a.created_at," +
            "'remainingSeats',MAX(a.capacity - (SELECT COUNT(*) FROM signups s WHERE s.activity_id = a.activity_id AND s.state = 'active'), 0)," +
            "'activeSignupCount',(SELECT COUNT(*) FROM signups s WHERE s.activity_id = a.activity_id AND s.state = 'active')," +
            "'signedByMe',CASE WHEN EXISTS (SELECT 1 FROM signups s WHERE s.activity_id = a.activity_id AND s.user_id = " + uid + " AND s.state = 'active') THEN json('true') ELSE json('false') END" +
            ")), '[]') FROM (SELECT * FROM activities ORDER BY activity_id DESC) a"
        return this.db.queryText(sql)
    }

    func mySignupsJson(userId: String): String {
        let uid = sqlText(userId)
        let sql = "SELECT COALESCE(json_group_array(json_object(" +
            "'id','sign_' || signup_id," +
            "'activityId','act_' || activity_id," +
            "'userId',user_id," +
            "'state',state," +
            "'createdAt',created_at," +
            "'cancelledAt',cancelled_at," +
            "'checkedIn',CASE WHEN checked_in = 1 THEN json('true') ELSE json('false') END" +
            ")), '[]') FROM (SELECT s.* FROM signups s WHERE s.user_id = " + uid +
            " AND s.signup_id = (SELECT MAX(s2.signup_id) FROM signups s2 WHERE s2.user_id = s.user_id AND s2.activity_id = s.activity_id) ORDER BY s.created_at DESC, s.signup_id DESC)"
        return this.db.queryText(sql)
    }

    func snapshotJson(userId: String): String {
        var user = this.userJson(userId)
        if (user.size == 0) {
            user = "null"
        }
        return "{\"user\":" + user + ",\"clubs\":" + this.clubsJson() + ",\"activities\":" +
            this.activitiesJson(userId) + ",\"mySignups\":" + this.mySignupsJson(userId) + "}"
    }

    func rosterPermission(userId: String, activityId: String): Outcome {
        let userCount = this.db.queryInt("SELECT COUNT(*) FROM users WHERE user_id = " + sqlText(userId))
        if (userCount == 0) {
            return Outcome(false, "user_missing", "请先登录后再操作")
        }
        let activityCount = this.db.queryInt("SELECT COUNT(*) FROM activities WHERE 'act_' || activity_id = " + sqlText(activityId))
        if (activityCount == 0) {
            return Outcome(false, "activity_missing", "这个活动不存在")
        }
        let managed = this.db.queryInt("SELECT COUNT(*) FROM activities a JOIN clubs c ON c.club_id = a.club_id WHERE 'act_' || a.activity_id = " + sqlText(activityId) + " AND c.leader_id = " + sqlText(userId))
        if (managed == 0) {
            return Outcome(false, "role_denied", "只有本社团负责人可以查看报名名单")
        }
        return Outcome(true, "ok", "名单已加载")
    }

    func rosterJson(activityId: String): String {
        let sql = "SELECT COALESCE(json_group_array(json_object(" +
            "'signupId','sign_' || s.signup_id," +
            "'userId',s.user_id," +
            "'name',s.user_name," +
            "'studentId',s.user_student_id," +
            "'college',s.user_college," +
            "'createdAt',s.created_at," +
            "'checkedIn',CASE WHEN s.checked_in = 1 THEN json('true') ELSE json('false') END" +
            ")), '[]') FROM (SELECT s.*, u.name AS user_name, u.student_id AS user_student_id, u.college AS user_college FROM signups s JOIN activities a ON a.activity_id = s.activity_id JOIN users u ON u.user_id = s.user_id WHERE 'act_' || a.activity_id = " + sqlText(activityId) + " AND s.state = 'active' ORDER BY s.created_at ASC, s.signup_id ASC) s"
        return this.db.queryText(sql)
    }
}

func routeRequest(request: String, service: CampusService): String {
    let lines = request.split("\r\n")
    if (lines.size == 0) {
        return httpResponse("400 Bad Request", errorBody("bad_request", "请求格式不正确"))
    }
    let requestLine = lines[0].split(" ")
    if (requestLine.size < 2) {
        return httpResponse("400 Bad Request", errorBody("bad_request", "请求格式不正确"))
    }
    let method = requestLine[0]
    let target = requestLine[1]
    let targetParts = target.split("?")
    let path = targetParts[0]
    var query = ""
    if (targetParts.size > 1) {
        query = targetParts[1]
    }

    if (method == "OPTIONS") {
        return httpResponse("204 No Content", "")
    }
    if (path == "/api/health" && method == "GET") {
        return httpResponse("200 OK", "{\"ok\":true,\"service\":\"campus-cangjie-server\",\"storage\":\"sqlite\"}")
    }
    if (path == "/api/login" && method == "POST") {
        let userId = queryValue(query, "userId")
        let result = service.login(userId)
        if (!result.ok) {
            return httpResponse("200 OK", actionBody(result, ""))
        }
        return httpResponse("200 OK", actionBody(result, service.snapshotJson(userId)))
    }
    if (path == "/api/snapshot" && method == "GET") {
        let userId = queryValue(query, "userId")
        let result = service.login(userId)
        if (!result.ok) {
            return httpResponse("200 OK", actionBody(result, ""))
        }
        return httpResponse("200 OK", actionBody(Outcome(true, "ok", "数据已加载"), service.snapshotJson(userId)))
    }
    if (path == "/api/signup" && method == "POST") {
        let userId = queryValue(query, "userId")
        let activityId = queryValue(query, "activityId")
        let result = service.signup(userId, activityId, currentMillis())
        if (!result.ok) {
            return httpResponse("200 OK", actionBody(result, ""))
        }
        return httpResponse("200 OK", actionBody(result, service.snapshotJson(userId)))
    }
    if (path == "/api/cancel" && method == "POST") {
        let userId = queryValue(query, "userId")
        let activityId = queryValue(query, "activityId")
        let result = service.cancelSignup(userId, activityId, currentMillis())
        if (!result.ok) {
            return httpResponse("200 OK", actionBody(result, ""))
        }
        return httpResponse("200 OK", actionBody(result, service.snapshotJson(userId)))
    }
    if (path == "/api/publish" && method == "POST") {
        let userId = queryValue(query, "userId")
        let title = queryValue(query, "title")
        let location = queryValue(query, "location")
        let summary = queryValue(query, "summary")
        let capacity = parseIntSafe(queryValue(query, "capacity"))
        let result = service.publishActivity(userId, title, location, summary, capacity, currentMillis())
        if (!result.ok) {
            return httpResponse("200 OK", actionBody(result, ""))
        }
        return httpResponse("200 OK", actionBody(result, service.snapshotJson(userId)))
    }
    if (path == "/api/roster" && method == "GET") {
        let userId = queryValue(query, "userId")
        let activityId = queryValue(query, "activityId")
        let permission = service.rosterPermission(userId, activityId)
        if (!permission.ok) {
            return httpResponse("200 OK", actionBody(permission, ""))
        }
        let roster = service.rosterJson(activityId)
        return httpResponse("200 OK", "{\"ok\":true,\"code\":\"ok\",\"message\":\"名单已加载\",\"roster\":" + roster + "}")
    }
    if (path == "/api/reset" && method == "POST") {
        let result = service.resetDemo(currentMillis())
        return httpResponse("200 OK", actionBody(result, ""))
    }
    return httpResponse("404 Not Found", errorBody("not_found", "接口不存在"))
}

func handleClient(client: TcpSocket, service: CampusService): Unit {
    let chunks = ArrayList<UInt8>()
    var complete = false
    var attempts: Int64 = 0
    while (attempts < 8 && !complete) {
        let buffer = Array<UInt8>(8192, repeat: 0)
        let count = client.read(buffer)
        if (count <= 0) {
            break
        }
        var i: Int64 = 0
        while (i < count) {
            chunks.add(buffer[i])
            i += 1
        }
        let current = String.fromUtf8(chunks.toArray())
        if (current.contains("\r\n\r\n")) {
            complete = true
        }
        attempts += 1
    }
    if (chunks.size == 0) {
        return
    }
    let request = String.fromUtf8(chunks.toArray())
    try {
        let response = routeRequest(request, service)
        client.write(response.toArray())
    } catch (e: Exception) {
        let response = httpResponse("500 Internal Server Error", errorBody("internal_error", "服务内部错误"))
        client.write(response.toArray())
    }
}

main() {
    let portText = getVariable("CAMPUS_PORT").getOrDefault({ => "18080" })
    var portNumber = parseIntSafe(portText)
    if (portNumber < 1 || portNumber > 65535) {
        portNumber = 18080
    }
    let port = UInt16(portNumber)
    let dbPath = getVariable("CAMPUS_DB").getOrDefault({ => "cangjie_server/data/campus.db" })

    let service = CampusService(dbPath)
    service.bootstrap()

    let server = TcpServerSocket(bindAt: IPSocketAddress("0.0.0.0", port))
    server.bind()
    println("CAMPUS_SERVER_READY http://127.0.0.1:" + port.toString())
    while (true) {
        let client = server.accept()
        try {
            handleClient(client, service)
        } catch (e: Exception) {
            println("request handling failed: " + e.message)
        }
        client.close()
    }
}

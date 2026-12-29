import std.collection.*
import std.collection.concurrent.*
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
foreign func sqlite3_bind_text(stmt: CPointer<UInt8>, index: Int32, value: CString, nByte: Int32,
    destructor: CPointer<UInt8>): Int32
foreign func sqlite3_bind_int64(stmt: CPointer<UInt8>, index: Int32, value: Int64): Int32

// Windows CNG (bcrypt.dll) supplies PBKDF2-HMAC-SHA256, SHA-256 and CSPRNG.
foreign func BCryptOpenAlgorithmProvider(phAlgorithm: CPointer<CPointer<UInt8>>,
    pszAlgId: CPointer<UInt16>, pszImplementation: CPointer<UInt16>, dwFlags: UInt32): Int32
foreign func BCryptCloseAlgorithmProvider(hAlgorithm: CPointer<UInt8>, dwFlags: UInt32): Int32
foreign func BCryptDeriveKeyPBKDF2(hPrf: CPointer<UInt8>, pbPassword: CPointer<UInt8>,
    cbPassword: UInt32, pbSalt: CPointer<UInt8>, cbSalt: UInt32, cIterations: UInt64,
    pbDerivedKey: CPointer<UInt8>, cbDerivedKey: UInt32, dwFlags: UInt32): Int32
foreign func BCryptCreateHash(hAlgorithm: CPointer<UInt8>, phHash: CPointer<CPointer<UInt8>>,
    pbHashObject: CPointer<UInt8>, cbHashObject: UInt32, pbSecret: CPointer<UInt8>,
    cbSecret: UInt32, dwFlags: UInt32): Int32
foreign func BCryptHashData(hHash: CPointer<UInt8>, pbInput: CPointer<UInt8>,
    cbInput: UInt32, dwFlags: UInt32): Int32
foreign func BCryptFinishHash(hHash: CPointer<UInt8>, pbOutput: CPointer<UInt8>,
    cbOutput: UInt32, dwFlags: UInt32): Int32
foreign func BCryptDestroyHash(hHash: CPointer<UInt8>): Int32
foreign func BCryptGenRandom(hAlgorithm: CPointer<UInt8>, pbBuffer: CPointer<UInt8>,
    cbBuffer: UInt32, dwFlags: UInt32): Int32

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

func databaseFailure(error: Exception): Outcome {
    let message = error.message
    if (message.split("database is locked").size > 1 || message.split("database table is locked").size > 1 ||
        message.split("SQLITE_BUSY").size > 1) {
        return Outcome(false, "service_busy", "服务繁忙，请稍后重试")
    }
    return Outcome(false, "internal_error", "服务内部错误，请稍后重试")
}

func isProductionDeployment(): Bool {
    return getVariable("CAMPUS_ENV").getOrDefault({ => "demo" }).trimAscii() == "production"
}

class AuthContext {
    let ok: Bool
    let userId: String
    let role: String

    init(ok: Bool, userId: String, role: String) {
        this.ok = ok
        this.userId = userId
        this.role = role
    }
}

class LoginResult {
    let ok: Bool
    let code: String
    let message: String
    let token: String
    let expiresAt: Int64

    init(ok: Bool, code: String, message: String, token: String, expiresAt: Int64) {
        this.ok = ok
        this.code = code
        this.message = message
        this.token = token
        this.expiresAt = expiresAt
    }
}

class SqlParam {
    let isText: Bool
    let text: String
    let number: Int64

    init(isText: Bool, text: String, number: Int64) {
        this.isText = isText
        this.text = text
        this.number = number
    }
}

func textParam(value: String): SqlParam {
    return SqlParam(true, value, 0)
}

func intParam(value: Int64): SqlParam {
    return SqlParam(false, "", value)
}

func currentMillis(): Int64 {
    let seconds = unsafe { time(CPointer<Int64>()) }
    return seconds * 1000
}

func passwordIterations(): Int64 {
    return 600000
}

func roleRank(role: String): Int64 {
    if (role == "system_admin") {
        return 2
    }
    if (role == "club_admin") {
        return 1
    }
    if (role == "student") {
        return 0
    }
    return -1
}

func isValidHexColor(value: String): Bool {
    let bytes = value.toArray()
    if (bytes.size != 7 || Int64(bytes[0]) != 35) {
        return false
    }
    for (i in 1..bytes.size) {
        let b = Int64(bytes[i])
        if (!((b >= 48 && b <= 57) || (b >= 65 && b <= 70) || (b >= 97 && b <= 102))) {
            return false
        }
    }
    return true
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

func asciiLower(value: String): String {
    let bytes = value.toArray()
    let out = ArrayList<UInt8>()
    for (b in bytes) {
        let code = Int64(b)
        if (code >= 65 && code <= 90) {
            out.add(UInt8(code + 32))
        } else {
            out.add(b)
        }
    }
    return String.fromUtf8(out.toArray())
}

func headerValue(headerText: String, wantedName: String): String {
    let wanted = asciiLower(wantedName)
    let lines = headerText.split("\r\n")
    for (line in lines) {
        let fields = line.split(":")
        if (fields.size >= 2) {
            if (asciiLower(fields[0].trimAscii()) == wanted) {
                return fields[1].trimAscii()
            }
        }
    }
    return ""
}

func headerBlock(request: String): String {
    let parts = request.split("\r\n\r\n")
    if (parts.size > 0) {
        return parts[0]
    }
    return ""
}

func requestBody(request: String): String {
    let parts = request.split("\r\n\r\n")
    if (parts.size > 1) {
        return parts[1]
    }
    return ""
}

func contentLengthOfRequest(request: String): Int64 {
    let headerText = headerBlock(request)
    if (headerValue(headerText, "transfer-encoding").size > 0) {
        return -1
    }
    let rawLength = headerValue(headerText, "content-length")
    if (rawLength.size == 0) {
        return 0
    }
    let parsed = parseIntSafe(rawLength)
    if (parsed < 0) {
        return -1
    }
    return parsed
}

func bearerTokenFromRequest(request: String): String {
    let authorization = headerValue(headerBlock(request), "authorization")
    let pieces = authorization.split(" ")
    if (pieces.size == 2 && asciiLower(pieces[0]) == "bearer" && pieces[1].size > 0) {
        return pieces[1]
    }
    return ""
}

func bytesToHex(bytes: Array<UInt8>): String {
    let digits: Array<String> = ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "a", "b", "c", "d", "e", "f"]
    var out = ""
    for (b in bytes) {
        let value = Int64(b)
        out = out + digits[value / 16] + digits[value % 16]
    }
    return out
}

func hexToBytes(text: String): Array<UInt8> {
    let chars = text.toArray()
    if (chars.size % 2 != 0) {
        return Array<UInt8>(0, repeat: 0)
    }
    let out = Array<UInt8>(chars.size / 2, repeat: 0)
    var i: Int64 = 0
    while (i < out.size) {
        let high = hexValue(chars[i * 2])
        let low = hexValue(chars[i * 2 + 1])
        if (high < 0 || low < 0) {
            return Array<UInt8>(0, repeat: 0)
        }
        out[i] = UInt8(high * 16 + low)
        i += 1
    }
    return out
}

func randomBytes(size: Int64): Array<UInt8> {
    let buffer = Array<UInt8>(size, repeat: 0)
    unsafe {
        let raw = acquireArrayRawData(buffer)
        let rc = BCryptGenRandom(CPointer<UInt8>(), raw.pointer, UInt32(size), 2)
        releaseArrayRawData(raw)
        if (rc != 0) {
            throw Exception("BCryptGenRandom failed: " + rc.toString())
        }
    }
    return buffer
}

func randomHex(byteCount: Int64): String {
    return bytesToHex(randomBytes(byteCount))
}

func openCngAlgorithm(hmac: Bool): CPointer<UInt8> {
    let algorithm: Array<UInt16> = [83, 72, 65, 50, 53, 54, 0]
    unsafe {
        let raw = acquireArrayRawData(algorithm)
        var handle = CPointer<UInt8>()
        let flags: UInt32 = if (hmac) { 8 } else { 0 }
        let rc = BCryptOpenAlgorithmProvider(inout handle, raw.pointer, CPointer<UInt16>(), flags)
        releaseArrayRawData(raw)
        if (rc != 0) {
            throw Exception("BCryptOpenAlgorithmProvider failed: " + rc.toString())
        }
        return handle
    }
}

func sha256Hex(value: String): String {
    let input = value.toArray()
    let output = Array<UInt8>(32, repeat: 0)
    let algorithm = openCngAlgorithm(false)
    unsafe {
        var hash = CPointer<UInt8>()
        let rc1 = BCryptCreateHash(algorithm, inout hash, CPointer<UInt8>(), 0, CPointer<UInt8>(), 0, 0)
        if (rc1 != 0) {
            BCryptCloseAlgorithmProvider(algorithm, 0)
            throw Exception("BCryptCreateHash failed: " + rc1.toString())
        }
        let inputRaw = acquireArrayRawData(input)
        let rc2 = BCryptHashData(hash, inputRaw.pointer, UInt32(input.size), 0)
        releaseArrayRawData(inputRaw)
        let outputRaw = acquireArrayRawData(output)
        let rc3 = BCryptFinishHash(hash, outputRaw.pointer, 32, 0)
        releaseArrayRawData(outputRaw)
        BCryptDestroyHash(hash)
        BCryptCloseAlgorithmProvider(algorithm, 0)
        if (rc2 != 0 || rc3 != 0) {
            throw Exception("SHA-256 failed: " + rc2.toString() + "/" + rc3.toString())
        }
    }
    return bytesToHex(output)
}

func pbkdf2Hex(password: String, saltHex: String, iterations: Int64): String {
    let salt = hexToBytes(saltHex)
    let passwordBytes = password.toArray()
    let output = Array<UInt8>(32, repeat: 0)
    let algorithm = openCngAlgorithm(true)
    unsafe {
        let passwordRaw = acquireArrayRawData(passwordBytes)
        let saltRaw = acquireArrayRawData(salt)
        let outputRaw = acquireArrayRawData(output)
        let rc = BCryptDeriveKeyPBKDF2(algorithm, passwordRaw.pointer, UInt32(passwordBytes.size),
            saltRaw.pointer, UInt32(salt.size), UInt64(iterations), outputRaw.pointer, 32, 0)
        releaseArrayRawData(passwordRaw)
        releaseArrayRawData(saltRaw)
        releaseArrayRawData(outputRaw)
        BCryptCloseAlgorithmProvider(algorithm, 0)
        if (rc != 0) {
            throw Exception("PBKDF2 failed: " + rc.toString())
        }
    }
    return bytesToHex(output)
}

func constantTimeEquals(left: String, right: String): Bool {
    let a = left.toArray()
    let b = right.toArray()
    if (a.size != b.size) {
        return false
    }
    var diff: Int64 = 0
    var i: Int64 = 0
    while (i < a.size) {
        diff = diff | (Int64(a[i]) ^ Int64(b[i]))
        i += 1
    }
    return diff == 0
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

func loginBody(result: LoginResult, snapshot: String): String {
    var body = "{\"ok\":" + boolJson(result.ok) + ",\"code\":" + jsonString(result.code) +
        ",\"message\":" + jsonString(result.message)
    if (result.ok) {
        body = body + ",\"token\":" + jsonString(result.token) + ",\"expiresAt\":" + result.expiresAt.toString()
        if (snapshot.size > 0) {
            body = body + ",\"snapshot\":" + snapshot
        }
    }
    return body + "}"
}

func authFailureStatus(code: String): String {
    if (code == "login_locked") {
        return "429 Too Many Requests"
    }
    if (code == "account_exists") {
        return "409 Conflict"
    }
    if (code == "internal_error") {
        return "500 Internal Server Error"
    }
    if (code == "invalid_credentials") {
        return "401 Unauthorized"
    }
    return "400 Bad Request"
}

func outcomeStatus(outcome: Outcome): String {
    if (outcome.ok) {
        return "200 OK"
    }
    if (outcome.code == "role_denied") {
        return "403 Forbidden"
    }
    if (outcome.code == "invalid_credentials") {
        return "401 Unauthorized"
    }
    if (outcome.code == "login_locked") {
        return "429 Too Many Requests"
    }
    if (outcome.code == "confirmation_failed") {
        return "400 Bad Request"
    }
    if (outcome.code == "account_missing") {
        return "404 Not Found"
    }
    if (outcome.code == "invalid_role") {
        return "400 Bad Request"
    }
    if (outcome.code == "last_system_admin" || outcome.code == "club_assignment_required" ||
        outcome.code == "signup_not_active" || outcome.code == "activity_started") {
        return "409 Conflict"
    }
    if (outcome.code == "internal_error") {
        return "500 Internal Server Error"
    }
    if (outcome.code == "service_busy") {
        return "503 Service Unavailable"
    }
    return "200 OK"
}

func httpResponse(status: String, body: String): String {
    return "HTTP/1.1 " + status + "\r\nContent-Type: application/json; charset=utf-8\r\n" +
        "Content-Length: " + body.toArray().size.toString() + "\r\n" +
        "Connection: close\r\nCache-Control: no-store\r\nX-Content-Type-Options: nosniff\r\n\r\n" + body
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
            this.exec("PRAGMA foreign_keys = ON")
            this.exec("PRAGMA synchronous = NORMAL")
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

    func bindAll(stmt: CPointer<UInt8>, params: Array<SqlParam>): ArrayList<CString> {
        let allocated = ArrayList<CString>()
        unsafe {
            var i: Int64 = 0
            while (i < params.size) {
                let param = params[i]
                var rc: Int32 = 0
                if (param.isText) {
                    let value = LibC.mallocCString(param.text)
                    allocated.add(value)
                    rc = sqlite3_bind_text(stmt, Int32(i + 1), value, -1, CPointer<UInt8>())
                } else {
                    rc = sqlite3_bind_int64(stmt, Int32(i + 1), param.number)
                }
                if (rc != 0) {
                    throw Exception("SQL bind failed: " + sqlite3_errmsg(this.handle).toString())
                }
                i += 1
            }
        }
        return allocated
    }

    func releaseBoundTexts(items: ArrayList<CString>): Unit {
        unsafe {
            var i: Int64 = 0
            while (i < items.size) {
                LibC.free(items[i])
                i += 1
            }
        }
    }

    func execBound(sql: String, params: Array<SqlParam>): Unit {
        unsafe {
            let cSql = LibC.mallocCString(sql)
            var stmt = CPointer<UInt8>()
            let rc = sqlite3_prepare_v2(this.handle, cSql, -1, inout stmt, CPointer<CPointer<UInt8>>())
            LibC.free(cSql)
            if (rc != 0) {
                throw Exception("SQL prepare failed: " + sqlite3_errmsg(this.handle).toString())
            }
            let allocated = this.bindAll(stmt, params)
            let stepRc = sqlite3_step(stmt)
            let message = if (stepRc == 100 || stepRc == 101) { "" } else { sqlite3_errmsg(this.handle).toString() }
            sqlite3_finalize(stmt)
            this.releaseBoundTexts(allocated)
            if (stepRc != 100 && stepRc != 101) {
                throw Exception("SQL step failed: " + message)
            }
        }
    }

    func queryTextBound(sql: String, params: Array<SqlParam>): String {
        unsafe {
            let cSql = LibC.mallocCString(sql)
            var stmt = CPointer<UInt8>()
            let rc = sqlite3_prepare_v2(this.handle, cSql, -1, inout stmt, CPointer<CPointer<UInt8>>())
            LibC.free(cSql)
            if (rc != 0) {
                throw Exception("SQL query prepare failed: " + sqlite3_errmsg(this.handle).toString())
            }
            let allocated = this.bindAll(stmt, params)
            let stepRc = sqlite3_step(stmt)
            var result: String = ""
            var message = ""
            if (stepRc == 100) {
                let textPtr = sqlite3_column_text(stmt, 0)
                if (!textPtr.isNull()) {
                    result = textPtr.toString()
                }
            } else if (stepRc != 101) {
                message = sqlite3_errmsg(this.handle).toString()
            }
            sqlite3_finalize(stmt)
            this.releaseBoundTexts(allocated)
            if (stepRc != 100 && stepRc != 101) {
                throw Exception("SQL query step failed: " + message)
            }
            return result
        }
    }

    func queryIntBound(sql: String, params: Array<SqlParam>): Int64 {
        unsafe {
            let cSql = LibC.mallocCString(sql)
            var stmt = CPointer<UInt8>()
            let rc = sqlite3_prepare_v2(this.handle, cSql, -1, inout stmt, CPointer<CPointer<UInt8>>())
            LibC.free(cSql)
            if (rc != 0) {
                throw Exception("SQL query prepare failed: " + sqlite3_errmsg(this.handle).toString())
            }
            let allocated = this.bindAll(stmt, params)
            let stepRc = sqlite3_step(stmt)
            var value: Int64 = 0
            var message = ""
            if (stepRc == 100) {
                value = sqlite3_column_int64(stmt, 0)
            } else if (stepRc != 101) {
                message = sqlite3_errmsg(this.handle).toString()
            }
            sqlite3_finalize(stmt)
            this.releaseBoundTexts(allocated)
            if (stepRc != 100 && stepRc != 101) {
                throw Exception("SQL query step failed: " + message)
            }
            return value
        }
    }
}

class CampusService {
    let db: SqliteDb

    init(dbPath: String) {
        this.db = SqliteDb(dbPath)
    }

    func enableWal(): Unit {
        this.db.exec("PRAGMA journal_mode = WAL")
    }

    func bootstrap(): Unit {
        this.db.exec("PRAGMA foreign_keys = ON")
        this.ensureSchema()
        this.ensureAuthSchema()
        if (this.db.queryInt("PRAGMA user_version") < 3) {
            this.migrateToV3(currentMillis())
        }
        let deploymentMode = getVariable("CAMPUS_ENV").getOrDefault({ => "demo" }).trimAscii()
        if (deploymentMode != "demo" && deploymentMode != "production") {
            throw Exception("CAMPUS_ENV 只能是 demo 或 production")
        }
        if (deploymentMode == "production") {
            if (this.db.queryInt("SELECT COUNT(*) FROM users") == 0) {
                this.bootstrapProductionAdmin()
            }
            return
        }
        if (this.db.queryInt("SELECT COUNT(*) FROM users") == 0) {
            let now = currentMillis()
            let outcome = this.resetDemo(now)
            if (!outcome.ok) {
                throw Exception(outcome.message)
            }
            this.seedMissingCredentials(now)
        } else {
            this.seedMissingCredentials(currentMillis())
        }
    }

    func bootstrapProductionAdmin(): Unit {
        let adminId = getVariable("CAMPUS_BOOTSTRAP_ADMIN_ID").getOrDefault({ => "" }).trimAscii()
        let adminPassword = getVariable("CAMPUS_BOOTSTRAP_ADMIN_PASSWORD").getOrDefault({ => "" })
        let adminName = getVariable("CAMPUS_BOOTSTRAP_ADMIN_NAME").getOrDefault({ => "系统管理员" }).trimAscii()
        let adminCollege = getVariable("CAMPUS_BOOTSTRAP_ADMIN_COLLEGE").getOrDefault({ => "系统管理" }).trimAscii()
        if (adminId.size < 5 || adminId.size > 20) {
            throw Exception("生产环境首次启动必须配置合法的 CAMPUS_BOOTSTRAP_ADMIN_ID（5 至 20 位数字）")
        }
        for (b in adminId.toArray()) {
            if (Int64(b) < 48 || Int64(b) > 57) {
                throw Exception("CAMPUS_BOOTSTRAP_ADMIN_ID 只能是 5 至 20 位数字")
            }
        }
        if (adminName.size == 0 || adminName.size > 60 || adminCollege.size == 0 || adminCollege.size > 100) {
            throw Exception("生产管理员姓名或学院配置不合法")
        }
        if (adminPassword.size < 12 || adminPassword.size > 128) {
            throw Exception("CAMPUS_BOOTSTRAP_ADMIN_PASSWORD 需要 12 至 128 个字符")
        }
        if (adminPassword == adminId || adminPassword == "Campus@2026") {
            throw Exception("生产管理员不能使用演示密码或与账号相同的密码")
        }
        var userId = "u_" + randomHex(8)
        while (this.db.queryIntBound("SELECT COUNT(*) FROM users WHERE user_id = ?", [textParam(userId)]) > 0) {
            userId = "u_" + randomHex(8)
        }
        let now = currentMillis()
        let salt = randomHex(16)
        let iterations = passwordIterations()
        let hash = pbkdf2Hex(adminPassword, salt, iterations)
        this.db.exec("BEGIN IMMEDIATE")
        try {
            this.db.execBound("INSERT INTO users(user_id,name,student_id,role,college) VALUES(?,?,?,'system_admin',?)",
                [textParam(userId), textParam(adminName), textParam(adminId), textParam(adminCollege)])
            this.db.execBound("INSERT INTO auth_credentials(user_id,password_hash,password_salt,iterations,algorithm,created_at,failed_attempts,locked_until) VALUES(?,?,?,?,?,?,0,0)",
                [textParam(userId), textParam(hash), textParam(salt), intParam(iterations),
                textParam("pbkdf2-hmac-sha256"), intParam(now)])
            this.auditEvent(userId, "bootstrap_admin", now)
            this.db.exec("COMMIT")
        } catch (e: Exception) {
            try {
                this.db.exec("ROLLBACK")
            } catch (e2: Exception) {
                // Ignore rollback errors and surface the original failure.
            }
            throw Exception("生产管理员初始化失败: " + e.message)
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

    func ensureAuthSchema(): Unit {
        let statements: Array<String> = [
            "CREATE TABLE IF NOT EXISTS auth_credentials (user_id TEXT PRIMARY KEY REFERENCES users(user_id) ON DELETE CASCADE, password_hash TEXT NOT NULL, password_salt TEXT NOT NULL, iterations INTEGER NOT NULL, algorithm TEXT NOT NULL, failed_attempts INTEGER NOT NULL DEFAULT 0, locked_until INTEGER NOT NULL DEFAULT 0, created_at INTEGER NOT NULL)",
            "CREATE TABLE IF NOT EXISTS auth_sessions (session_id INTEGER PRIMARY KEY AUTOINCREMENT, user_id TEXT NOT NULL REFERENCES users(user_id) ON DELETE CASCADE, token_hash TEXT NOT NULL UNIQUE, created_at INTEGER NOT NULL, expires_at INTEGER NOT NULL, revoked_at INTEGER NOT NULL DEFAULT 0, last_seen_at INTEGER NOT NULL)",
            "CREATE TABLE IF NOT EXISTS auth_events (event_id INTEGER PRIMARY KEY AUTOINCREMENT, user_id TEXT, event TEXT NOT NULL, created_at INTEGER NOT NULL)",
            "CREATE UNIQUE INDEX IF NOT EXISTS uq_users_student_id ON users(student_id)",
            "CREATE INDEX IF NOT EXISTS ix_auth_sessions_user ON auth_sessions(user_id)"
        ]
        for (statement in statements) {
            this.db.exec(statement)
        }
    }

    func migrateToV3(now: Int64): Unit {
        this.db.exec("PRAGMA foreign_keys = OFF")
        this.db.exec("BEGIN IMMEDIATE")
        try {
            this.db.exec("CREATE TABLE IF NOT EXISTS club_admins (club_id TEXT NOT NULL REFERENCES clubs(club_id) ON DELETE CASCADE, user_id TEXT NOT NULL REFERENCES users(user_id) ON DELETE CASCADE, assigned_at INTEGER NOT NULL, assigned_by TEXT, PRIMARY KEY (club_id, user_id))")
            this.db.exec("INSERT OR IGNORE INTO club_admins(club_id,user_id,assigned_at,assigned_by) SELECT club_id,leader_id," + now.toString() + ",'migration' FROM clubs WHERE leader_id <> ''")

            this.db.exec("CREATE TABLE users_v3 (user_id TEXT PRIMARY KEY, name TEXT NOT NULL, student_id TEXT NOT NULL, role TEXT NOT NULL CHECK (role IN ('student','club_admin','system_admin')), college TEXT NOT NULL)")
            this.db.exec("INSERT INTO users_v3(user_id,name,student_id,role,college) SELECT user_id,name,student_id,CASE role WHEN 'leader' THEN 'club_admin' WHEN 'admin' THEN 'system_admin' ELSE 'student' END,college FROM users")
            this.db.exec("DROP TABLE users")
            this.db.exec("ALTER TABLE users_v3 RENAME TO users")
            this.db.exec("CREATE UNIQUE INDEX IF NOT EXISTS uq_users_student_id ON users(student_id)")

            this.db.exec("CREATE TABLE clubs_v3 (club_id TEXT PRIMARY KEY, name TEXT NOT NULL, intro TEXT NOT NULL, accent TEXT NOT NULL)")
            this.db.exec("INSERT INTO clubs_v3(club_id,name,intro,accent) SELECT club_id,name,intro,accent FROM clubs")
            this.db.exec("DROP TABLE clubs")
            this.db.exec("ALTER TABLE clubs_v3 RENAME TO clubs")

            this.db.exec("CREATE TABLE signups_v3 (signup_id INTEGER PRIMARY KEY AUTOINCREMENT, activity_id INTEGER NOT NULL REFERENCES activities(activity_id), user_id TEXT NOT NULL REFERENCES users(user_id), state TEXT NOT NULL CHECK (state IN ('active','cancelled','removed')), created_at INTEGER NOT NULL, cancelled_at INTEGER NOT NULL DEFAULT 0, checked_in INTEGER NOT NULL DEFAULT 0 CHECK (checked_in IN (0,1)), removed_at INTEGER NOT NULL DEFAULT 0, removed_by TEXT)")
            this.db.exec("INSERT INTO signups_v3(signup_id,activity_id,user_id,state,created_at,cancelled_at,checked_in,removed_at,removed_by) SELECT signup_id,activity_id,user_id,state,created_at,cancelled_at,checked_in,0,NULL FROM signups")
            this.db.exec("DROP TABLE signups")
            this.db.exec("ALTER TABLE signups_v3 RENAME TO signups")
            this.db.exec("CREATE UNIQUE INDEX IF NOT EXISTS uq_signup_active ON signups(activity_id, user_id) WHERE state = 'active'")
            this.db.exec("CREATE INDEX IF NOT EXISTS ix_signups_activity ON signups(activity_id, state)")

            let fkErrors = this.db.queryInt("SELECT COUNT(*) FROM pragma_foreign_key_check")
            if (fkErrors != 0) {
                throw Exception("v3 migration foreign key check failed: " + fkErrors.toString())
            }
            this.db.exec("PRAGMA user_version = 3")
            this.db.exec("COMMIT")
        } catch (e: Exception) {
            try {
                this.db.exec("ROLLBACK")
            } catch (e2: Exception) {
                // Keep the original migration error.
            }
            try {
                this.db.exec("PRAGMA foreign_keys = ON")
            } catch (e3: Exception) {
                // Best effort restore.
            }
            throw Exception("v3 migration failed: " + e.message)
        }
        this.db.exec("PRAGMA foreign_keys = ON")
    }

    func seedPassword(): String {
        let configured = getVariable("CAMPUS_SEED_PASSWORD").getOrDefault({ => "Campus@2026" })
        if (configured.size == 0) {
            return "Campus@2026"
        }
        return configured
    }

    func seedMissingCredentials(now: Int64): Unit {
        let userIds: Array<String> = ["u_wang", "u_li", "u_zhou", "u_zhao", "u_admin"]
        let initialPassword = this.seedPassword()
        for (userId in userIds) {
            let existing = this.db.queryIntBound("SELECT COUNT(*) FROM auth_credentials WHERE user_id = ?",
                [textParam(userId)])
            if (existing == 0) {
                let userExists = this.db.queryIntBound("SELECT COUNT(*) FROM users WHERE user_id = ?",
                    [textParam(userId)])
                if (userExists > 0) {
                    let salt = randomHex(16)
                    let hash = pbkdf2Hex(initialPassword, salt, passwordIterations())
                    this.db.execBound("INSERT INTO auth_credentials(user_id,password_hash,password_salt,iterations,algorithm,created_at,failed_attempts,locked_until) VALUES(?,?,?,?,?,?,0,0)",
                        [textParam(userId), textParam(hash), textParam(salt), intParam(passwordIterations()),
                        textParam("pbkdf2-hmac-sha256"), intParam(now)])
                }
            }
        }
    }

    func auditEvent(userId: String, event: String, now: Int64): Unit {
        this.db.execBound("INSERT INTO auth_events(user_id,event,created_at) VALUES(?,?,?)",
            [textParam(userId), textParam(event), intParam(now)])
    }

    func addSeedUser(userId: String, name: String, studentId: String, role: String, college: String): Unit {
        this.db.exec("INSERT INTO users(user_id,name,student_id,role,college) VALUES(" +
            sqlText(userId) + "," + sqlText(name) + "," + sqlText(studentId) + "," + sqlText(role) + "," +
            sqlText(college) + ")")
    }

    func addSeedClub(clubId: String, name: String, intro: String, leaderId: String, accent: String): Unit {
        this.db.exec("INSERT INTO clubs(club_id,name,intro,accent) VALUES(" +
            sqlText(clubId) + "," + sqlText(name) + "," + sqlText(intro) + "," +
            sqlText(accent) + ")")
        this.db.exec("INSERT INTO club_admins(club_id,user_id,assigned_at,assigned_by) VALUES(" +
            sqlText(clubId) + "," + sqlText(leaderId) + "," + currentMillis().toString() + ",'seed')")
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

        this.addSeedUser("u_wang", "王同学", "20241001", "student", "计算机学院")
        this.addSeedUser("u_li", "李同学", "20241002", "club_admin", "计算机学院")
        this.addSeedUser("u_zhou", "周同学", "20241003", "club_admin", "设计学院")
        this.addSeedUser("u_zhao", "赵同学", "20241004", "club_admin", "外国语学院")
        this.addSeedUser("u_admin", "余老师", "T0001", "system_admin", "学生工作处")
        for (i in 0..oldNames.size) {
            var college = "人文学院"
            if (i % 2 == 0) {
                college = "计算机学院"
            }
            this.addSeedUser("seed_student_" + i.toString(), oldNames[i], (20241101 + i).toString(), "student", college)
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
        if (isProductionDeployment()) {
            return Outcome(false, "not_found", "接口不存在")
        }
        this.db.exec("BEGIN IMMEDIATE")
        try {
            this.db.exec("DELETE FROM auth_events")
            this.db.exec("DELETE FROM auth_sessions")
            this.db.exec("DELETE FROM auth_credentials")
            this.db.exec("DELETE FROM club_admins")
            this.db.exec("DELETE FROM signups")
            this.db.exec("DELETE FROM activities")
            this.db.exec("DELETE FROM clubs")
            this.db.exec("DELETE FROM users")
            this.db.exec("DELETE FROM sqlite_sequence WHERE name IN ('signups','activities','auth_sessions','auth_events')")
            this.seedData(now)
            this.seedMissingCredentials(now)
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

    func sessionTtlMs(): Int64 {
        let configured = getVariable("CAMPUS_SESSION_TTL_HOURS").getOrDefault({ => "168" })
        var hours = parseIntSafe(configured)
        if (hours < 1 || hours > 2160) {
            hours = 168
        }
        return hours * 3600000
    }

    func issueSession(userId: String, now: Int64): LoginResult {
        let token = randomHex(32)
        let expiresAt = now + this.sessionTtlMs()
        this.db.execBound("INSERT INTO auth_sessions(user_id,token_hash,created_at,expires_at,revoked_at,last_seen_at) VALUES(?,?,?,?,0,?)",
            [textParam(userId), textParam(sha256Hex(token)), intParam(now), intParam(expiresAt), intParam(now)])
        return LoginResult(true, "logged_in", "登录成功", token, expiresAt)
    }

    func authenticateToken(token: String, now: Int64): AuthContext {
        if (token.size == 0) {
            return AuthContext(false, "", "")
        }
        let tokenHash = sha256Hex(token)
        let userId = this.db.queryTextBound("SELECT user_id FROM auth_sessions WHERE token_hash = ? AND revoked_at = 0 AND expires_at > ?",
            [textParam(tokenHash), intParam(now)])
        if (userId.size == 0) {
            return AuthContext(false, "", "")
        }
        let role = this.db.queryTextBound("SELECT role FROM users WHERE user_id = ?", [textParam(userId)])
        if (role.size == 0) {
            return AuthContext(false, "", "")
        }
        this.db.execBound("UPDATE auth_sessions SET last_seen_at = ? WHERE token_hash = ?",
            [intParam(now), textParam(tokenHash)])
        return AuthContext(true, userId, role)
    }

    func revokeSession(token: String, userId: String, now: Int64): Outcome {
        this.db.execBound("UPDATE auth_sessions SET revoked_at = ? WHERE token_hash = ? AND revoked_at = 0",
            [intParam(now), textParam(sha256Hex(token))])
        this.auditEvent(userId, "logout", now)
        return Outcome(true, "logged_out", "已退出登录")
    }

    func deleteOwnAccount(userId: String, password: String, now: Int64): Outcome {
        if (password.size == 0 || password.size > 128) {
            return Outcome(false, "confirmation_failed", "密码不正确，账号未注销")
        }
        this.db.exec("BEGIN IMMEDIATE")
        try {
            let role = this.db.queryTextBound("SELECT role FROM users WHERE user_id = ?", [textParam(userId)])
            let credentialCount = this.db.queryIntBound(
                "SELECT COUNT(*) FROM auth_credentials WHERE user_id = ?", [textParam(userId)])
            if (role.size == 0 || credentialCount == 0) {
                this.db.exec("ROLLBACK")
                return Outcome(false, "account_missing", "账号不存在或已注销")
            }
            let hash = this.db.queryTextBound("SELECT password_hash FROM auth_credentials WHERE user_id = ?",
                [textParam(userId)])
            let salt = this.db.queryTextBound("SELECT password_salt FROM auth_credentials WHERE user_id = ?",
                [textParam(userId)])
            let iterations = this.db.queryIntBound(
                "SELECT iterations FROM auth_credentials WHERE user_id = ?", [textParam(userId)])
            let lockedUntil = this.db.queryIntBound(
                "SELECT locked_until FROM auth_credentials WHERE user_id = ?", [textParam(userId)])
            if (lockedUntil > now) {
                this.db.exec("ROLLBACK")
                return Outcome(false, "login_locked", "登录失败次数过多，请稍后再试")
            }
            let computed = pbkdf2Hex(password, salt, iterations)
            if (!constantTimeEquals(computed, hash)) {
                let failed = this.db.queryIntBound(
                    "SELECT failed_attempts FROM auth_credentials WHERE user_id = ?", [textParam(userId)])
                let next = failed + 1
                if (next >= 5) {
                    this.db.execBound(
                        "UPDATE auth_credentials SET failed_attempts = 0, locked_until = ? WHERE user_id = ?",
                        [intParam(now + 15 * 60000), textParam(userId)])
                    this.auditEvent(userId, "delete_account_locked", now)
                    this.db.exec("COMMIT")
                    return Outcome(false, "login_locked", "密码校验失败次数过多，请 15 分钟后再试")
                }
                this.db.execBound("UPDATE auth_credentials SET failed_attempts = ? WHERE user_id = ?",
                    [intParam(next), textParam(userId)])
                this.auditEvent(userId, "delete_account_fail", now)
                this.db.exec("COMMIT")
                return Outcome(false, "confirmation_failed", "密码不正确，账号未注销")
            }
            if (role == "system_admin" &&
                this.db.queryInt("SELECT COUNT(*) FROM users WHERE role = 'system_admin'") <= 1) {
                this.db.exec("ROLLBACK")
                return Outcome(false, "last_system_admin", "不能注销最后一个系统管理员，请先任命其他系统管理员")
            }
            this.db.execBound("DELETE FROM club_admins WHERE user_id = ?", [textParam(userId)])
            this.db.execBound("DELETE FROM auth_sessions WHERE user_id = ?", [textParam(userId)])
            this.db.execBound("DELETE FROM auth_credentials WHERE user_id = ?", [textParam(userId)])
            this.db.execBound("DELETE FROM auth_events WHERE user_id = ?", [textParam(userId)])
            let tombstoneStudentId = "deleted_" + userId + "_" + now.toString()
            this.db.execBound(
                "UPDATE users SET name = '已注销用户', student_id = ?, college = '已注销', role = 'student' WHERE user_id = ?",
                [textParam(tombstoneStudentId), textParam(userId)])
            this.auditEvent(userId, "account_deleted", now)
            this.db.exec("COMMIT")
            return Outcome(true, "account_deleted", "账号已注销，历史报名已匿名保留")
        } catch (e: Exception) {
            try {
                this.db.exec("ROLLBACK")
            } catch (e2: Exception) {
                // Ignore rollback errors and surface the original failure.
            }
            return databaseFailure(e)
        }
    }

    func registerStudent(studentId: String, name: String, college: String, password: String, now: Int64): LoginResult {
        let cleanId = studentId.trimAscii()
        let cleanName = name.trimAscii()
        let cleanCollege = college.trimAscii()
        if (cleanId.size < 5 || cleanId.size > 20) {
            return LoginResult(false, "invalid_student_id", "学号需为 5 至 20 位数字", "", 0)
        }
        for (b in cleanId.toArray()) {
            if (Int64(b) < 48 || Int64(b) > 57) {
                return LoginResult(false, "invalid_student_id", "学号需为 5 至 20 位数字", "", 0)
            }
        }
        if (cleanName.size == 0 || cleanName.size > 60) {
            return LoginResult(false, "invalid_name", "请填写姓名，长度不能超过 60 字节", "", 0)
        }
        if (cleanCollege.size == 0 || cleanCollege.size > 100) {
            return LoginResult(false, "invalid_college", "请填写学院，长度不能超过 100 字节", "", 0)
        }
        if (password.size < 10 || password.size > 128) {
            return LoginResult(false, "invalid_password", "密码长度需为 10 至 128 个字符", "", 0)
        }
        if (password == cleanId) {
            return LoginResult(false, "invalid_password", "密码不能与学号相同", "", 0)
        }

        let salt = randomHex(16)
        let iterations: Int64 = passwordIterations()
        let hash = pbkdf2Hex(password, salt, iterations)
        this.db.exec("BEGIN IMMEDIATE")
        try {
            let exists = this.db.queryIntBound("SELECT COUNT(*) FROM users WHERE student_id = ?", [textParam(cleanId)])
            if (exists > 0) {
                this.db.exec("ROLLBACK")
                return LoginResult(false, "account_exists", "这个学号已经注册过了", "", 0)
            }
            var userId = ""
            var attempts: Int64 = 0
            while (attempts < 5 && userId.size == 0) {
                let candidate = "u_" + randomHex(8)
                let used = this.db.queryIntBound("SELECT COUNT(*) FROM users WHERE user_id = ?", [textParam(candidate)])
                if (used == 0) {
                    userId = candidate
                }
                attempts += 1
            }
            if (userId.size == 0) {
                this.db.exec("ROLLBACK")
                return LoginResult(false, "internal_error", "注册失败，请稍后重试", "", 0)
            }
            this.db.execBound("INSERT INTO users(user_id,name,student_id,role,college) VALUES(?,?,?,'student',?)",
                [textParam(userId), textParam(cleanName), textParam(cleanId), textParam(cleanCollege)])
            this.db.execBound("INSERT INTO auth_credentials(user_id,password_hash,password_salt,iterations,algorithm,created_at,failed_attempts,locked_until) VALUES(?,?,?,?,?,?,0,0)",
                [textParam(userId), textParam(hash), textParam(salt), intParam(iterations),
                textParam("pbkdf2-hmac-sha256"), intParam(now)])
            let session = this.issueSession(userId, now)
            this.auditEvent(userId, "register", now)
            this.db.exec("COMMIT")
            return LoginResult(true, "registered", "注册成功，已自动登录", session.token, session.expiresAt)
        } catch (e: Exception) {
            try {
                this.db.exec("ROLLBACK")
            } catch (e2: Exception) {
                // Ignore rollback errors and return the public error.
            }
            return LoginResult(false, "internal_error", "注册失败，请稍后重试", "", 0)
        }
    }

    func loginWithPassword(studentId: String, password: String, now: Int64): LoginResult {
        let cleanId = studentId.trimAscii()
        let invalid = LoginResult(false, "invalid_credentials", "账号或密码不正确", "", 0)
        if (cleanId.size == 0 || cleanId.size > 20 || password.size == 0 || password.size > 128) {
            return invalid
        }
        this.db.exec("BEGIN IMMEDIATE")
        try {
            let userId = this.db.queryTextBound("SELECT user_id FROM users WHERE student_id = ?", [textParam(cleanId)])
            let credentialCount = this.db.queryIntBound("SELECT COUNT(*) FROM auth_credentials WHERE user_id = ?",
                [textParam(userId)])
            if (userId.size == 0 || credentialCount == 0) {
                let _ = pbkdf2Hex(password, "00112233445566778899aabbccddeeff", passwordIterations())
                this.db.exec("ROLLBACK")
                return invalid
            }
            let hash = this.db.queryTextBound("SELECT password_hash FROM auth_credentials WHERE user_id = ?",
                [textParam(userId)])
            let salt = this.db.queryTextBound("SELECT password_salt FROM auth_credentials WHERE user_id = ?",
                [textParam(userId)])
            let iterations = this.db.queryIntBound("SELECT iterations FROM auth_credentials WHERE user_id = ?",
                [textParam(userId)])
            let lockedUntil = this.db.queryIntBound("SELECT locked_until FROM auth_credentials WHERE user_id = ?",
                [textParam(userId)])
            if (lockedUntil > now) {
                this.db.exec("ROLLBACK")
                return LoginResult(false, "login_locked", "登录失败次数过多，请稍后再试", "", 0)
            }
            let computed = pbkdf2Hex(password, salt, iterations)
            if (!constantTimeEquals(computed, hash)) {
                let failed = this.db.queryIntBound("SELECT failed_attempts FROM auth_credentials WHERE user_id = ?",
                    [textParam(userId)])
                let next = failed + 1
                if (next >= 5) {
                    this.db.execBound("UPDATE auth_credentials SET failed_attempts = 0, locked_until = ? WHERE user_id = ?",
                        [intParam(now + 15 * 60000), textParam(userId)])
                    this.auditEvent(userId, "login_locked", now)
                    this.db.exec("COMMIT")
                    return LoginResult(false, "login_locked", "登录失败次数过多，请 15 分钟后再试", "", 0)
                }
                this.db.execBound("UPDATE auth_credentials SET failed_attempts = ? WHERE user_id = ?",
                    [intParam(next), textParam(userId)])
                this.auditEvent(userId, "login_fail", now)
                this.db.exec("COMMIT")
                return invalid
            }
            this.db.execBound("UPDATE auth_credentials SET failed_attempts = 0, locked_until = 0 WHERE user_id = ?",
                [textParam(userId)])
            let session = this.issueSession(userId, now)
            this.auditEvent(userId, "login_ok", now)
            this.db.exec("COMMIT")
            return session
        } catch (e: Exception) {
            try {
                this.db.exec("ROLLBACK")
            } catch (e2: Exception) {
                // Ignore rollback errors and return the public error.
            }
            return LoginResult(false, "internal_error", "服务内部错误，请稍后重试", "", 0)
        }
    }

    func signup(userId: String, activityId: String, now: Int64): Outcome {
        this.db.exec("BEGIN IMMEDIATE")
        try {
            let role = this.db.queryText("SELECT role FROM users WHERE user_id = " + sqlText(userId))
            if (role.size == 0) {
                this.db.exec("ROLLBACK")
                return Outcome(false, "user_missing", "请先登录后再报名")
            }
            let key = sqlText(activityId)
            let activityCount = this.db.queryInt("SELECT COUNT(*) FROM activities WHERE 'act_' || activity_id = " + key)
            if (activityCount == 0) {
                this.db.exec("ROLLBACK")
                return Outcome(false, "activity_missing", "这个活动不存在")
            }
            let removedByAdmin = this.db.queryInt("SELECT COUNT(*) FROM signups s JOIN activities a ON a.activity_id = s.activity_id WHERE 'act_' || a.activity_id = " + key + " AND s.user_id = " + sqlText(userId) + " AND s.state = 'removed'")
            if (removedByAdmin > 0) {
                this.db.exec("ROLLBACK")
                return Outcome(false, "removed_by_admin", "你已被管理员清退，不能再次报名这个活动")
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
            return databaseFailure(e)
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
            return databaseFailure(e)
        }
    }

    func publishActivity(userId: String, clubId: String, title: String, location: String, summary: String, capacity: Int64, now: Int64): Outcome {
        this.db.exec("BEGIN IMMEDIATE")
        try {
            let role = this.db.queryText("SELECT role FROM users WHERE user_id = " + sqlText(userId))
            if (role.size == 0) {
                this.db.exec("ROLLBACK")
                return Outcome(false, "user_missing", "请先登录后再发布")
            }
            if (roleRank(role) < 1) {
                this.db.exec("ROLLBACK")
                return Outcome(false, "role_denied", "只有社团管理员或系统管理员可以发布活动")
            }
            let targetClubId = clubId.trimAscii()
            let clubCount = this.db.queryIntBound("SELECT COUNT(*) FROM clubs WHERE club_id = ?", [textParam(targetClubId)])
            if (targetClubId.size == 0 || clubCount == 0) {
                this.db.exec("ROLLBACK")
                return Outcome(false, "club_missing", "请选择要发布活动的社团")
            }
            if (role != "system_admin") {
                let assigned = this.db.queryIntBound("SELECT COUNT(*) FROM club_admins WHERE club_id = ? AND user_id = ?",
                    [textParam(targetClubId), textParam(userId)])
                if (assigned == 0) {
                    this.db.exec("ROLLBACK")
                    return Outcome(false, "role_denied", "只能发布所属社团的活动")
                }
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
                sqlText(targetClubId) + "," + sqlText(cleanTitle) + "," + sqlText(finalSummary) + "," + sqlText(cleanLocation) + "," +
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
            return databaseFailure(e)
        }
    }

    func userJson(userId: String): String {
        let sql = "SELECT json_object(" +
            "'id',u.user_id," +
            "'name',u.name," +
            "'studentId',u.student_id," +
            "'role',u.role," +
            "'college',u.college," +
            "'roles',CASE u.role " +
            "WHEN 'system_admin' THEN json('[\"student\",\"club_admin\",\"system_admin\"]') " +
            "WHEN 'club_admin' THEN json('[\"student\",\"club_admin\"]') " +
            "ELSE json('[\"student\"]') END," +
            "'managedClubIds',CASE u.role " +
            "WHEN 'system_admin' THEN (SELECT COALESCE(json_group_array(c.club_id),'[]') FROM clubs c) " +
            "WHEN 'club_admin' THEN (SELECT COALESCE(json_group_array(ca.club_id),'[]') FROM club_admins ca WHERE ca.user_id = u.user_id) " +
            "ELSE json('[]') END" +
            ") FROM users u WHERE u.user_id = " + sqlText(userId)
        return this.db.queryText(sql)
    }

    func clubsJson(): String {
        return this.db.queryText("SELECT COALESCE(json_group_array(json_object('id',c.club_id,'name',c.name,'intro',c.intro,'accent',c.accent,'adminIds',(SELECT COALESCE(json_group_array(ca.user_id),'[]') FROM club_admins ca WHERE ca.club_id = c.club_id))), '[]') FROM clubs c")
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
            "'signedByMe',CASE WHEN EXISTS (SELECT 1 FROM signups s WHERE s.activity_id = a.activity_id AND s.user_id = " + uid + " AND s.state = 'active') THEN json('true') ELSE json('false') END," +
            "'removedByMe',CASE WHEN EXISTS (SELECT 1 FROM signups s WHERE s.activity_id = a.activity_id AND s.user_id = " + uid + " AND s.state = 'removed') THEN json('true') ELSE json('false') END" +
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
        var productionMode = "false"
        if (isProductionDeployment()) {
            productionMode = "true"
        }
        return "{\"user\":" + user + ",\"clubs\":" + this.clubsJson() + ",\"activities\":" +
            this.activitiesJson(userId) + ",\"mySignups\":" + this.mySignupsJson(userId) +
            ",\"productionMode\":" + productionMode + "}"
    }

    func canManageClub(userId: String, role: String, clubId: String): Bool {
        if (role == "system_admin") {
            return true
        }
        if (role != "club_admin") {
            return false
        }
        let assigned = this.db.queryIntBound("SELECT COUNT(*) FROM club_admins WHERE club_id = ? AND user_id = ?",
            [textParam(clubId), textParam(userId)])
        return assigned > 0
    }

    func rosterPermission(userId: String, activityId: String): Outcome {
        let role = this.db.queryTextBound("SELECT role FROM users WHERE user_id = ?", [textParam(userId)])
        if (role.size == 0) {
            return Outcome(false, "user_missing", "请先登录后再操作")
        }
        let activityClub = this.db.queryTextBound("SELECT club_id FROM activities WHERE 'act_' || activity_id = ?",
            [textParam(activityId)])
        if (activityClub.size == 0) {
            return Outcome(false, "activity_missing", "这个活动不存在")
        }
        if (!this.canManageClub(userId, role, activityClub)) {
            return Outcome(false, "role_denied", "只有本社团管理员或系统管理员可以查看报名名单")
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

    func removeSignup(operatorId: String, signupKey: String, now: Int64): Outcome {
        this.db.exec("BEGIN IMMEDIATE")
        try {
            let operatorRole = this.db.queryTextBound("SELECT role FROM users WHERE user_id = ?", [textParam(operatorId)])
            if (operatorRole.size == 0) {
                this.db.exec("ROLLBACK")
                return Outcome(false, "user_missing", "请先登录后再操作")
            }
            let signupId = this.db.queryIntBound("SELECT signup_id FROM signups WHERE 'sign_' || signup_id = ? AND state = 'active'",
                [textParam(signupKey)])
            if (signupId == 0) {
                this.db.exec("ROLLBACK")
                return Outcome(false, "signup_not_active", "这个报名已取消、已清退或不存在")
            }
            let activityClub = this.db.queryTextBound("SELECT a.club_id FROM signups s JOIN activities a ON a.activity_id = s.activity_id WHERE s.signup_id = ? AND s.state = 'active'",
                [intParam(signupId)])
            if (activityClub.size == 0) {
                this.db.exec("ROLLBACK")
                return Outcome(false, "activity_missing", "这个活动不存在")
            }
            if (!this.canManageClub(operatorId, operatorRole, activityClub)) {
                this.db.exec("ROLLBACK")
                return Outcome(false, "role_denied", "只有本社团管理员或系统管理员可以清退报名者")
            }
            let startAt = this.db.queryIntBound("SELECT a.start_at FROM signups s JOIN activities a ON a.activity_id = s.activity_id WHERE s.signup_id = ?",
                [intParam(signupId)])
            if (now >= startAt) {
                this.db.exec("ROLLBACK")
                return Outcome(false, "activity_started", "活动已经开始，不能清退报名者")
            }
            this.db.execBound("UPDATE signups SET state = 'removed', removed_at = ?, removed_by = ? WHERE signup_id = ? AND state = 'active'",
                [intParam(now), textParam(operatorId), intParam(signupId)])
            this.auditEvent(operatorId, "remove_signup", now)
            this.db.exec("COMMIT")
            return Outcome(true, "removed", "已清退该报名者")
        } catch (e: Exception) {
            try {
                this.db.exec("ROLLBACK")
            } catch (e2: Exception) {
                // Ignore rollback errors and return the public error.
            }
            return databaseFailure(e)
        }
    }

    func adminUsersJson(search: String): String {
        let clean = search.trimAscii()
        let pattern = "%" + clean + "%"
        let sql = "SELECT COALESCE(json_group_array(json_object(" +
            "'id',u.user_id," +
            "'name',u.name," +
            "'studentId',u.student_id," +
            "'role',u.role," +
            "'college',u.college," +
            "'roles',CASE u.role " +
            "WHEN 'system_admin' THEN json('[\"student\",\"club_admin\",\"system_admin\"]') " +
            "WHEN 'club_admin' THEN json('[\"student\",\"club_admin\"]') " +
            "ELSE json('[\"student\"]') END," +
            "'managedClubIds',CASE u.role " +
            "WHEN 'system_admin' THEN (SELECT COALESCE(json_group_array(c.club_id),'[]') FROM clubs c) " +
            "WHEN 'club_admin' THEN (SELECT COALESCE(json_group_array(ca.club_id),'[]') FROM club_admins ca WHERE ca.user_id = u.user_id) " +
            "ELSE json('[]') END" +
            ")), '[]') FROM (SELECT * FROM users WHERE ? = '' OR name LIKE ? OR student_id LIKE ? ORDER BY user_id) u"
        return this.db.queryTextBound(sql, [textParam(clean), textParam(pattern), textParam(pattern)])
    }

    func setUserRole(actorId: String, targetUserId: String, newRole: String, now: Int64): Outcome {
        if (roleRank(newRole) < 0) {
            return Outcome(false, "invalid_role", "未知的角色")
        }
        this.db.exec("BEGIN IMMEDIATE")
        try {
            let actorRole = this.db.queryTextBound("SELECT role FROM users WHERE user_id = ?", [textParam(actorId)])
            if (actorRole != "system_admin") {
                this.db.exec("ROLLBACK")
                return Outcome(false, "role_denied", "只有系统管理员可以管理账号角色")
            }
            let currentRole = this.db.queryTextBound("SELECT role FROM users WHERE user_id = ?", [textParam(targetUserId)])
            if (currentRole.size == 0) {
                this.db.exec("ROLLBACK")
                return Outcome(false, "user_missing", "这个账号不存在")
            }
            if (newRole == "club_admin") {
                let clubCount = this.db.queryIntBound("SELECT COUNT(*) FROM club_admins WHERE user_id = ?",
                    [textParam(targetUserId)])
                if (clubCount == 0) {
                    this.db.exec("ROLLBACK")
                    return Outcome(false, "club_assignment_required", "请先为该账号分配至少一个社团")
                }
            }
            if (currentRole == "system_admin" && newRole != "system_admin") {
                let systemAdminCount = this.db.queryIntBound("SELECT COUNT(*) FROM users WHERE role = 'system_admin'", [])
                if (systemAdminCount <= 1) {
                    this.db.exec("ROLLBACK")
                    return Outcome(false, "last_system_admin", "不能移除最后一个系统管理员")
                }
            }
            if (newRole == "student") {
                this.db.execBound("DELETE FROM club_admins WHERE user_id = ?", [textParam(targetUserId)])
            }
            this.db.execBound("UPDATE users SET role = ? WHERE user_id = ?",
                [textParam(newRole), textParam(targetUserId)])
            this.auditEvent(actorId, "role_changed", now)
            this.db.exec("COMMIT")
            return Outcome(true, "role_changed", "已更新账号的最高角色")
        } catch (e: Exception) {
            try {
                this.db.exec("ROLLBACK")
            } catch (e2: Exception) {
                // Ignore rollback errors and return the public error.
            }
            return databaseFailure(e)
        }
    }

    func changeClubAdmin(actorId: String, targetUserId: String, clubId: String, add: Bool, now: Int64): Outcome {
        this.db.exec("BEGIN IMMEDIATE")
        try {
            let actorRole = this.db.queryTextBound("SELECT role FROM users WHERE user_id = ?", [textParam(actorId)])
            if (actorRole != "system_admin") {
                this.db.exec("ROLLBACK")
                return Outcome(false, "role_denied", "只有系统管理员可以管理社团管理员")
            }
            let targetRole = this.db.queryTextBound("SELECT role FROM users WHERE user_id = ?", [textParam(targetUserId)])
            if (targetRole.size == 0) {
                this.db.exec("ROLLBACK")
                return Outcome(false, "user_missing", "这个账号不存在")
            }
            let clubCount = this.db.queryIntBound("SELECT COUNT(*) FROM clubs WHERE club_id = ?", [textParam(clubId)])
            if (clubCount == 0) {
                this.db.exec("ROLLBACK")
                return Outcome(false, "club_missing", "这个社团不存在")
            }
            if (add) {
                this.db.execBound("INSERT OR IGNORE INTO club_admins(club_id,user_id,assigned_at,assigned_by) VALUES(?,?,?,?)",
                    [textParam(clubId), textParam(targetUserId), intParam(now), textParam(actorId)])
                if (targetRole == "student") {
                    this.db.execBound("UPDATE users SET role = 'club_admin' WHERE user_id = ? AND role = 'student'",
                        [textParam(targetUserId)])
                }
                this.auditEvent(actorId, "club_admin_added", now)
                this.db.exec("COMMIT")
                return Outcome(true, "club_admin_added", "已添加社团管理员")
            }
            this.db.execBound("DELETE FROM club_admins WHERE club_id = ? AND user_id = ?",
                [textParam(clubId), textParam(targetUserId)])
            if (targetRole == "club_admin") {
                let remaining = this.db.queryIntBound("SELECT COUNT(*) FROM club_admins WHERE user_id = ?",
                    [textParam(targetUserId)])
                if (remaining == 0) {
                    this.db.execBound("UPDATE users SET role = 'student' WHERE user_id = ? AND role = 'club_admin'",
                        [textParam(targetUserId)])
                }
            }
            this.auditEvent(actorId, "club_admin_removed", now)
            this.db.exec("COMMIT")
            return Outcome(true, "club_admin_removed", "已移除社团管理员")
        } catch (e: Exception) {
            try {
                this.db.exec("ROLLBACK")
            } catch (e2: Exception) {
                // Ignore rollback errors and return the public error.
            }
            return databaseFailure(e)
        }
    }

    func createClub(actorId: String, name: String, intro: String, accent: String, now: Int64): Outcome {
        this.db.exec("BEGIN IMMEDIATE")
        try {
            let actorRole = this.db.queryTextBound("SELECT role FROM users WHERE user_id = ?", [textParam(actorId)])
            if (actorRole != "system_admin") {
                this.db.exec("ROLLBACK")
                return Outcome(false, "role_denied", "只有系统管理员可以创建社团")
            }
            let cleanName = name.trimAscii()
            let cleanIntro = intro.trimAscii()
            let cleanAccent = accent.trimAscii()
            if (cleanName.size == 0) {
                this.db.exec("ROLLBACK")
                return Outcome(false, "club_name_empty", "请填写社团名称")
            }
            if (cleanName.size > 60) {
                this.db.exec("ROLLBACK")
                return Outcome(false, "club_name_too_long", "社团名称最多 60 字节")
            }
            if (cleanIntro.size > 300) {
                this.db.exec("ROLLBACK")
                return Outcome(false, "club_intro_too_long", "社团简介最多 300 字节")
            }
            var finalAccent = cleanAccent
            if (finalAccent.size == 0) {
                finalAccent = "#2F6BFF"
            }
            if (!isValidHexColor(finalAccent)) {
                this.db.exec("ROLLBACK")
                return Outcome(false, "club_accent_invalid", "主题色需要是 #RRGGBB 格式")
            }
            var clubId = "club_" + randomHex(8)
            var attempts = 0
            while (this.db.queryIntBound("SELECT COUNT(*) FROM clubs WHERE club_id = ?", [textParam(clubId)]) > 0) {
                attempts += 1
                if (attempts >= 8) {
                    this.db.exec("ROLLBACK")
                    return Outcome(false, "internal_error", "社团编号生成失败，请重试")
                }
                clubId = "club_" + randomHex(8)
            }
            this.db.execBound("INSERT INTO clubs(club_id,name,intro,accent) VALUES(?,?,?,?)",
                [textParam(clubId), textParam(cleanName), textParam(cleanIntro), textParam(finalAccent)])
            this.auditEvent(actorId, "club_created", now)
            this.db.exec("COMMIT")
            return Outcome(true, "club_created", "社团已创建")
        } catch (e: Exception) {
            try {
                this.db.exec("ROLLBACK")
            } catch (e2: Exception) {
                // Ignore rollback errors and return the public error.
            }
            return databaseFailure(e)
        }
    }

    func dissolveClub(actorId: String, clubId: String, now: Int64): Outcome {
        let cleanClubId = clubId.trimAscii()
        this.db.exec("BEGIN IMMEDIATE")
        try {
            let actorRole = this.db.queryTextBound("SELECT role FROM users WHERE user_id = ?", [textParam(actorId)])
            if (actorRole != "system_admin") {
                this.db.exec("ROLLBACK")
                return Outcome(false, "role_denied", "只有系统管理员可以解散社团")
            }
            let exists = this.db.queryIntBound("SELECT COUNT(*) FROM clubs WHERE club_id = ?", [textParam(cleanClubId)])
            if (exists == 0) {
                this.db.exec("ROLLBACK")
                return Outcome(false, "club_missing", "社团不存在或已被解散")
            }
            let activityCount = this.db.queryIntBound("SELECT COUNT(*) FROM activities WHERE club_id = ?", [textParam(cleanClubId)])
            let signupCount = this.db.queryIntBound("SELECT COUNT(*) FROM signups WHERE activity_id IN (SELECT activity_id FROM activities WHERE club_id = ?)", [textParam(cleanClubId)])
            this.db.execBound("DELETE FROM signups WHERE activity_id IN (SELECT activity_id FROM activities WHERE club_id = ?)", [textParam(cleanClubId)])
            this.db.execBound("DELETE FROM activities WHERE club_id = ?", [textParam(cleanClubId)])
            this.db.execBound("DELETE FROM club_admins WHERE club_id = ?", [textParam(cleanClubId)])
            this.db.execBound("DELETE FROM clubs WHERE club_id = ?", [textParam(cleanClubId)])
            this.db.exec("UPDATE users SET role = 'student' WHERE role = 'club_admin' AND NOT EXISTS (SELECT 1 FROM club_admins ca WHERE ca.user_id = users.user_id)")
            this.auditEvent(actorId, "club_dissolved", now)
            this.db.exec("COMMIT")
            return Outcome(true, "club_dissolved", "已解散社团，删除 " + activityCount.toString() + " 个活动、" + signupCount.toString() + " 条报名记录")
        } catch (e: Exception) {
            try {
                this.db.exec("ROLLBACK")
            } catch (e2: Exception) {
                // Ignore rollback errors and return the public error.
            }
            return databaseFailure(e)
        }
    }

    func signupHistoryJson(userId: String, role: String, search: String, state: String, activityId: String): String {
        if (role != "system_admin" && role != "club_admin") {
            return "[]"
        }
        let cleanSearch = search.trimAscii()
        let cleanState = state.trimAscii()
        let cleanActivity = activityId.trimAscii()
        var filters = " WHERE 1 = 1"
        if (role != "system_admin") {
            filters += " AND a.club_id IN (SELECT club_id FROM club_admins WHERE user_id = " + sqlText(userId) + ")"
        }
        if (cleanState.size > 0) {
            filters += " AND s.state = " + sqlText(cleanState)
        }
        if (cleanActivity.size > 0) {
            filters += " AND 'act_' || a.activity_id = " + sqlText(cleanActivity)
        }
        if (cleanSearch.size > 0) {
            let pattern = sqlText("%" + cleanSearch + "%")
            filters += " AND (u.name LIKE " + pattern + " OR u.student_id LIKE " + pattern +
                " OR a.title LIKE " + pattern + " OR c.name LIKE " + pattern + ")"
        }
        let sql = "SELECT COALESCE(json_group_array(json_object(" +
            "'signupId','sign_' || s.signup_id," +
            "'activityId','act_' || s.activity_id," +
            "'activityTitle',s.activity_title," +
            "'clubId',s.activity_club_id," +
            "'clubName',s.club_name," +
            "'userId',s.user_id," +
            "'name',s.user_name," +
            "'studentId',s.user_student_id," +
            "'college',s.user_college," +
            "'state',s.state," +
            "'createdAt',s.created_at," +
            "'cancelledAt',s.cancelled_at," +
            "'removedAt',s.removed_at," +
            "'removedBy',COALESCE(s.removed_by,'')," +
            "'removedByName',COALESCE(s.removed_by_name,'')," +
            "'checkedIn',CASE WHEN s.checked_in = 1 THEN json('true') ELSE json('false') END" +
            ")), '[]') FROM (SELECT s.signup_id,s.activity_id,s.user_id,s.state,s.created_at,s.cancelled_at,s.checked_in,s.removed_at,s.removed_by,a.title AS activity_title,a.club_id AS activity_club_id,c.name AS club_name,u.name AS user_name,u.student_id AS user_student_id,u.college AS user_college,COALESCE(rb.name,'') AS removed_by_name FROM signups s JOIN activities a ON a.activity_id = s.activity_id JOIN clubs c ON c.club_id = a.club_id JOIN users u ON u.user_id = s.user_id LEFT JOIN users rb ON rb.user_id = s.removed_by" +
            filters + " ORDER BY s.created_at DESC, s.signup_id DESC) s"
        return this.db.queryText(sql)
    }
}

func routeRequest(request: String, service: CampusService): String {
    let headerText = headerBlock(request)
    let lines = headerText.split("\r\n")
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
    let now = currentMillis()

    if (path == "/api/health" && method == "GET") {
        return httpResponse("200 OK", "{\"ok\":true,\"service\":\"campus-cangjie-server\",\"storage\":\"sqlite\"}")
    }
    if (path == "/api/auth/login" && method == "POST") {
        let body = requestBody(request)
        let result = service.loginWithPassword(queryValue(body, "studentId"), queryValue(body, "password"), now)
        if (!result.ok) {
            return httpResponse(authFailureStatus(result.code), errorBody(result.code, result.message))
        }
        let auth = service.authenticateToken(result.token, now)
        if (!auth.ok) {
            return httpResponse("500 Internal Server Error", errorBody("internal_error", "登录状态创建失败"))
        }
        return httpResponse("200 OK", loginBody(result, service.snapshotJson(auth.userId)))
    }
    if (path == "/api/auth/register" && method == "POST") {
        let body = requestBody(request)
        let result = service.registerStudent(queryValue(body, "studentId"), queryValue(body, "name"),
            queryValue(body, "college"), queryValue(body, "password"), now)
        if (!result.ok) {
            return httpResponse(authFailureStatus(result.code), errorBody(result.code, result.message))
        }
        let auth = service.authenticateToken(result.token, now)
        if (!auth.ok) {
            return httpResponse("500 Internal Server Error", errorBody("internal_error", "登录状态创建失败"))
        }
        return httpResponse("201 Created", loginBody(result, service.snapshotJson(auth.userId)))
    }
    if (path == "/api/login") {
        return httpResponse("404 Not Found", errorBody("not_found", "接口不存在"))
    }

    let token = bearerTokenFromRequest(request)
    let auth = service.authenticateToken(token, now)
    if (!auth.ok) {
        return httpResponse("401 Unauthorized", errorBody("session_invalid", "登录已失效，请重新登录"))
    }

    if (path == "/api/account/delete" && method == "POST") {
        let body = requestBody(request)
        let result = service.deleteOwnAccount(auth.userId, queryValue(body, "password"), now)
        return httpResponse(outcomeStatus(result), actionBody(result, ""))
    }
    if (path == "/api/auth/logout" && method == "POST") {
        let result = service.revokeSession(token, auth.userId, now)
        return httpResponse("200 OK", actionBody(result, ""))
    }
    if (path == "/api/snapshot" && method == "GET") {
        let result = Outcome(true, "ok", "数据已加载")
        return httpResponse("200 OK", actionBody(result, service.snapshotJson(auth.userId)))
    }
    if (path == "/api/signup" && method == "POST") {
        let activityId = queryValue(query, "activityId")
        let result = service.signup(auth.userId, activityId, now)
        if (!result.ok) {
            return httpResponse(outcomeStatus(result), actionBody(result, ""))
        }
        return httpResponse("200 OK", actionBody(result, service.snapshotJson(auth.userId)))
    }
    if (path == "/api/cancel" && method == "POST") {
        let activityId = queryValue(query, "activityId")
        let result = service.cancelSignup(auth.userId, activityId, now)
        if (!result.ok) {
            return httpResponse(outcomeStatus(result), actionBody(result, ""))
        }
        return httpResponse("200 OK", actionBody(result, service.snapshotJson(auth.userId)))
    }
    if (path == "/api/publish" && method == "POST") {
        let clubId = queryValue(query, "clubId")
        let title = queryValue(query, "title")
        let location = queryValue(query, "location")
        let summary = queryValue(query, "summary")
        let capacity = parseIntSafe(queryValue(query, "capacity"))
        let result = service.publishActivity(auth.userId, clubId, title, location, summary, capacity, now)
        if (!result.ok) {
            return httpResponse(outcomeStatus(result), actionBody(result, ""))
        }
        return httpResponse("200 OK", actionBody(result, service.snapshotJson(auth.userId)))
    }
    if (path == "/api/roster" && method == "GET") {
        let activityId = queryValue(query, "activityId")
        let permission = service.rosterPermission(auth.userId, activityId)
        if (!permission.ok) {
            return httpResponse(outcomeStatus(permission), actionBody(permission, ""))
        }
        let roster = service.rosterJson(activityId)
        return httpResponse("200 OK", "{\"ok\":true,\"code\":\"ok\",\"message\":\"名单已加载\",\"roster\":" + roster + "}")
    }
    if (path == "/api/roster/remove" && method == "POST") {
        let signupId = queryValue(query, "signupId")
        let result = service.removeSignup(auth.userId, signupId, now)
        if (!result.ok) {
            return httpResponse(outcomeStatus(result), actionBody(result, ""))
        }
        return httpResponse("200 OK", actionBody(result, service.snapshotJson(auth.userId)))
    }
    if (path == "/api/signup-history" && method == "GET") {
        if (auth.role != "system_admin" && auth.role != "club_admin") {
            return httpResponse("403 Forbidden", errorBody("role_denied", "只有管理员可以查询历史报名"))
        }
        let historyState = queryValue(query, "state").trimAscii()
        if (historyState.size > 0 && historyState != "active" && historyState != "cancelled" && historyState != "removed") {
            return httpResponse("400 Bad Request", errorBody("bad_request", "state 只能是 active、cancelled 或 removed"))
        }
        let records = service.signupHistoryJson(auth.userId, auth.role, queryValue(query, "query"),
            historyState, queryValue(query, "activityId"))
        return httpResponse("200 OK", "{\"ok\":true,\"code\":\"ok\",\"message\":\"历史报名已加载\",\"records\":" + records + "}")
    }
    if (path == "/api/admin/users" && method == "GET") {
        if (auth.role != "system_admin") {
            return httpResponse("403 Forbidden", errorBody("role_denied", "只有系统管理员可以查看用户与角色"))
        }
        let users = service.adminUsersJson(queryValue(query, "query"))
        return httpResponse("200 OK", "{\"ok\":true,\"code\":\"ok\",\"message\":\"用户列表已加载\",\"users\":" + users + "}")
    }
    if (path == "/api/admin/users/role" && method == "POST") {
        if (auth.role != "system_admin") {
            return httpResponse("403 Forbidden", errorBody("role_denied", "只有系统管理员可以管理账号角色"))
        }
        let result = service.setUserRole(auth.userId, queryValue(query, "userId"), queryValue(query, "role"), now)
        if (!result.ok) {
            return httpResponse(outcomeStatus(result), actionBody(result, ""))
        }
        return httpResponse("200 OK", actionBody(result, service.snapshotJson(auth.userId)))
    }
    if (path == "/api/admin/clubs/admins" && method == "POST") {
        if (auth.role != "system_admin") {
            return httpResponse("403 Forbidden", errorBody("role_denied", "只有系统管理员可以管理社团管理员"))
        }
        let action = queryValue(query, "action")
        if (action != "add" && action != "remove") {
            return httpResponse("400 Bad Request", errorBody("bad_request", "action 只能是 add 或 remove"))
        }
        let result = service.changeClubAdmin(auth.userId, queryValue(query, "userId"),
            queryValue(query, "clubId"), action == "add", now)
        if (!result.ok) {
            return httpResponse(outcomeStatus(result), actionBody(result, ""))
        }
        return httpResponse("200 OK", actionBody(result, service.snapshotJson(auth.userId)))
    }
    if (path == "/api/admin/clubs" && method == "POST") {
        if (auth.role != "system_admin") {
            return httpResponse("403 Forbidden", errorBody("role_denied", "只有系统管理员可以创建社团"))
        }
        let result = service.createClub(auth.userId, queryValue(query, "name"),
            queryValue(query, "intro"), queryValue(query, "accent"), now)
        if (!result.ok) {
            return httpResponse(outcomeStatus(result), actionBody(result, ""))
        }
        return httpResponse("200 OK", actionBody(result, service.snapshotJson(auth.userId)))
    }
    if (path == "/api/admin/clubs/dissolve" && method == "POST") {
        if (auth.role != "system_admin") {
            return httpResponse("403 Forbidden", errorBody("role_denied", "只有系统管理员可以解散社团"))
        }
        let result = service.dissolveClub(auth.userId, queryValue(query, "clubId"), now)
        if (!result.ok) {
            return httpResponse(outcomeStatus(result), actionBody(result, ""))
        }
        return httpResponse("200 OK", actionBody(result, service.snapshotJson(auth.userId)))
    }
    if (path == "/api/reset" && method == "POST") {
        if (isProductionDeployment()) {
            return httpResponse("404 Not Found", errorBody("not_found", "接口不存在"))
        }
        if (auth.role != "system_admin") {
            return httpResponse("403 Forbidden", errorBody("role_denied", "只有系统管理员可以重置演示数据"))
        }
        let result = service.resetDemo(now)
        if (result.ok) {
            service.auditEvent(auth.userId, "reset", now)
        }
        return httpResponse("200 OK", actionBody(result, ""))
    }
    return httpResponse("404 Not Found", errorBody("not_found", "接口不存在"))
}

func handleClient(client: TcpSocket, service: CampusService): Unit {
    let chunks = ArrayList<UInt8>()
    var attempts: Int64 = 0
    var expectedTotal: Int64 = -1
    var payloadTooLarge = false
    var malformedLength = false
    var headerTooLarge = false
    while (attempts < 16) {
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
        let parts = current.split("\r\n\r\n")
        if (parts.size > 1) {
            let headerBytes = parts[0].toArray().size + 4
            if (headerBytes > 16384) {
                headerTooLarge = true
                break
            }
            let contentLength = contentLengthOfRequest(current)
            if (contentLength < 0) {
                malformedLength = true
                break
            }
            if (contentLength > 8192) {
                payloadTooLarge = true
                break
            }
            expectedTotal = headerBytes + contentLength
            if (chunks.size >= expectedTotal) {
                break
            }
        }
        attempts += 1
    }
    if (chunks.size == 0) {
        return
    }
    if (headerTooLarge) {
        client.write(httpResponse("431 Request Header Fields Too Large", errorBody("header_too_large", "请求头过大")).toArray())
        return
    }
    if (payloadTooLarge) {
        client.write(httpResponse("413 Payload Too Large", errorBody("payload_too_large", "请求体过大")).toArray())
        return
    }
    if (malformedLength) {
        client.write(httpResponse("400 Bad Request", errorBody("bad_request", "请求格式不正确")).toArray())
        return
    }
    let request = String.fromUtf8(chunks.toArray())
    let startedAt = currentMillis()
    let requestLine = headerBlock(request).split("\r\n")[0].split(" ")
    var methodForLog = "?"
    var pathForLog = "?"
    if (requestLine.size >= 2) {
        methodForLog = requestLine[0]
        pathForLog = requestLine[1].split("?")[0]
    }
    var response = ""
    try {
        response = routeRequest(request, service)
        client.write(response.toArray())
    } catch (e: Exception) {
        let failure = databaseFailure(e)
        response = httpResponse(outcomeStatus(failure), actionBody(failure, ""))
        client.write(response.toArray())
    }
    let statusCode = response.split(" ")[1]
    println("CAMPUS_HTTP " + methodForLog + " " + pathForLog + " " + statusCode + " " +
        (currentMillis() - startedAt).toString() + "ms")
}

func workerLoop(queue: ArrayBlockingQueue<TcpSocket>, dbPath: String): Unit {
    let service = CampusService(dbPath)
    while (true) {
        let client = queue.remove()
        try {
            handleClient(client, service)
        } catch (e: Exception) {
            println("worker request handling failed")
        }
        try {
            client.close()
        } catch (e: Exception) {
            // The response has already been handled; ignore close errors.
        }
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
    let bindAddress = getVariable("CAMPUS_BIND").getOrDefault({ => "127.0.0.1" })
    let workerCount = max(1, min(64, parseIntSafe(getVariable("CAMPUS_WORKERS").getOrDefault({ => "8" }))))
    let queueCapacity = max(1, min(1024, parseIntSafe(getVariable("CAMPUS_QUEUE_CAPACITY").getOrDefault({ => "64" }))))

    let service = CampusService(dbPath)
    service.bootstrap()
    service.enableWal()
    let queue = ArrayBlockingQueue<TcpSocket>(queueCapacity)
    for (_ in 0..workerCount) {
        spawn { => workerLoop(queue, dbPath) }
    }

    let server = TcpServerSocket(bindAt: IPSocketAddress(bindAddress, port))
    server.bind()
    println("CAMPUS_SERVER_READY http://127.0.0.1:" + port.toString() + " (bind " + bindAddress +
        ", workers " + workerCount.toString() + ", queue " + queueCapacity.toString() + ")")
    while (true) {
        let client = server.accept()
        if (!queue.tryAdd(client)) {
            try {
                client.write(httpResponse("503 Service Unavailable",
                    errorBody("server_busy", "服务繁忙，请稍后重试")).toArray())
            } catch (e: Exception) {
                println("queue overflow response failed: " + e.message)
            }
            try {
                client.close()
            } catch (e: Exception) {
                // Ignore close errors after rejecting an overloaded request.
            }
        }
    }
}

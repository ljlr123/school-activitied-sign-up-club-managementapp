import std.collection.*

class User {
    let id: String
    let name: String
    let role: String

    init(id: String, name: String, role: String) {
        this.id = id
        this.name = name
        this.role = role
    }
}

class Activity {
    let id: String
    let title: String
    let location: String
    let leaderId: String
    let capacity: Int64
    let signStartAt: Int64
    let signEndAt: Int64
    let startAt: Int64
    let state: String

    init(id: String, title: String, location: String, leaderId: String, capacity: Int64,
        signStartAt: Int64, signEndAt: Int64, startAt: Int64, state: String) {
        this.id = id
        this.title = title
        this.location = location
        this.leaderId = leaderId
        this.capacity = capacity
        this.signStartAt = signStartAt
        this.signEndAt = signEndAt
        this.startAt = startAt
        this.state = state
    }
}

class Signup {
    let id: String
    let activityId: String
    let userId: String
    var active: Bool

    init(id: String, activityId: String, userId: String, active: Bool) {
        this.id = id
        this.activityId = activityId
        this.userId = userId
        this.active = active
    }
}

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

class CampusCore {
    let users: ArrayList<User> = ArrayList<User>()
    let activities: ArrayList<Activity> = ArrayList<Activity>()
    let signups: ArrayList<Signup> = ArrayList<Signup>()
    var nextSignupNo: Int64 = 1
    var nextActivityNo: Int64 = 1
    var lastCreatedActivityId: String = ""

    init() {
        users.add(User("u_stu", "Wang", "student"))
        users.add(User("u_stu2", "Chen", "student"))
        users.add(User("u_stu3", "Lin", "student"))
        users.add(User("u_leader", "Li", "leader"))
        users.add(User("u_other", "Zhou", "leader"))

        activities.add(Activity("act_prog", "Programming Contest", "Library Hall", "u_leader",
            3, 0, 100, 200, "open"))
        activities.add(Activity("act_photo", "Campus Photo Walk", "Center Lake", "u_other",
            1, 0, 100, 200, "open"))
        activities.add(Activity("act_future", "Welcome Volunteers", "Student Center", "u_leader",
            5, 50, 100, 150, "open"))

        signups.add(Signup("sign_1", "act_prog", "u_stu2", true))
        nextSignupNo = 2
        nextActivityNo = 4
    }

    func userRole(userId: String): String {
        for (u in users) {
            if (u.id == userId) {
                return u.role
            }
        }
        return ""
    }

    func activeCount(activityId: String): Int64 {
        var count: Int64 = 0
        for (s in signups) {
            if (s.activityId == activityId && s.active) {
                count += 1
            }
        }
        return count
    }

    func signup(userId: String, activityId: String, now: Int64): Outcome {
        let role = userRole(userId)
        if (role == "") {
            return Outcome(false, "user_missing", "Please log in first")
        }
        if (role != "student") {
            return Outcome(false, "role_denied", "Only students can sign up")
        }

        var found: Bool = false
        var state: String = ""
        var capacity: Int64 = 0
        var signStartAt: Int64 = 0
        var signEndAt: Int64 = 0
        var startAt: Int64 = 0
        for (a in activities) {
            if (a.id == activityId) {
                found = true
                state = a.state
                capacity = a.capacity
                signStartAt = a.signStartAt
                signEndAt = a.signEndAt
                startAt = a.startAt
            }
        }
        if (!found) {
            return Outcome(false, "activity_missing", "Activity not found")
        }
        if (state != "open") {
            return Outcome(false, "not_open", "Signup is not open")
        }
        if (now < signStartAt) {
            return Outcome(false, "not_started", "Signup has not started")
        }
        if (now > signEndAt) {
            return Outcome(false, "closed", "Signup has closed")
        }
        if (now >= startAt) {
            return Outcome(false, "ended", "Activity already started")
        }

        for (s in signups) {
            if (s.userId == userId && s.activityId == activityId && s.active) {
                return Outcome(false, "duplicate", "You already signed up")
            }
        }
        if (activeCount(activityId) >= capacity) {
            return Outcome(false, "full", "No seats left")
        }

        signups.add(Signup("sign_" + nextSignupNo.toString(), activityId, userId, true))
        nextSignupNo += 1
        return Outcome(true, "signed", "Signup recorded; seat reserved")
    }

    func cancel(userId: String, activityId: String, now: Int64): Outcome {
        if (userRole(userId) == "") {
            return Outcome(false, "user_missing", "Please log in first")
        }

        var found: Bool = false
        var signEndAt: Int64 = 0
        for (a in activities) {
            if (a.id == activityId) {
                found = true
                signEndAt = a.signEndAt
            }
        }
        if (!found) {
            return Outcome(false, "activity_missing", "Activity not found")
        }

        for (s in signups) {
            if (s.userId == userId && s.activityId == activityId && s.active) {
                if (now > signEndAt) {
                    return Outcome(false, "closed", "Signup has closed; cannot cancel")
                }
                s.active = false
                return Outcome(true, "cancelled", "Signup cancelled; seat returned")
            }
        }
        return Outcome(false, "not_signed", "No active signup to cancel")
    }

    func canManage(userId: String, activityId: String): Bool {
        for (a in activities) {
            if (a.id == activityId) {
                return a.leaderId == userId
            }
        }
        return false
    }

    func createActivity(userId: String, title: String, location: String, capacity: Int64, now: Int64): Outcome {
        if (userRole(userId) != "leader") {
            return Outcome(false, "role_denied", "Only club leaders can publish")
        }
        if (title.size == 0) {
            return Outcome(false, "title_empty", "Title is required")
        }
        if (location.size == 0) {
            return Outcome(false, "location_empty", "Location is required")
        }
        if (capacity < 1 || capacity > 500) {
            return Outcome(false, "capacity_invalid", "Capacity must be an integer from 1 to 500")
        }

        let id = "act_" + nextActivityNo.toString()
        nextActivityNo += 1
        activities.add(Activity(id, title, location, userId, capacity, now, now + 200, now + 300, "open"))
        lastCreatedActivityId = id
        return Outcome(true, "created", "Activity published and signup opened")
    }

    func rosterNames(activityId: String): String {
        var result: String = ""
        for (s in signups) {
            if (s.activityId == activityId && s.active) {
                var display: String = s.userId
                for (u in users) {
                    if (u.id == s.userId) {
                        display = u.name
                    }
                }
                if (result.size > 0) {
                    result = result + ", "
                }
                result = result + display
            }
        }
        if (result.size == 0) {
            return "(empty)"
        }
        return result
    }
}

class Checker {
    var passed: Int64 = 0
    var failed: Int64 = 0

    func check(name: String, condition: Bool): Unit {
        if (condition) {
            passed += 1
            println("[PASS] " + name)
        } else {
            failed += 1
            println("[FAIL] " + name)
        }
    }

    func report(): Unit {
        println("----------------------------------------")
        println("Passed: " + passed.toString() + " | Failed: " + failed.toString())
        if (failed == 0) {
            println("RESULT: ALL CHECKS PASSED")
        } else {
            println("RESULT: CHECKS FAILED")
        }
    }
}

main() {
    println("Campus Core - Cangjie business rules demonstration")
    println("Standalone rule-core demo; it is not wired to the HarmonyOS UI.")
    println("")

    let checker = Checker()

    let c1 = CampusCore()
    checker.check("seed: one active signup already exists for act_prog",
        c1.activeCount("act_prog") == 1)
    let r1 = c1.signup("u_stu", "act_prog", 10)
    checker.check("student signup succeeds", r1.ok && r1.code == "signed")
    checker.check("signup consumes exactly one seat", c1.activeCount("act_prog") == 2)
    let r2 = c1.signup("u_stu", "act_prog", 11)
    checker.check("duplicate signup is rejected", !r2.ok && r2.code == "duplicate")
    checker.check("duplicate signup consumes no seat", c1.activeCount("act_prog") == 2)
    let r3 = c1.cancel("u_stu", "act_prog", 20)
    checker.check("cancel before deadline succeeds", r3.ok && r3.code == "cancelled")
    checker.check("cancel returns the seat", c1.activeCount("act_prog") == 1)
    let r4 = c1.signup("u_stu", "act_prog", 30)
    checker.check("a cancelled student can sign up again", r4.ok)
    checker.check("re-signup leaves exactly one active record", c1.activeCount("act_prog") == 2)

    let c2 = CampusCore()
    checker.check("last seat can be taken", c2.signup("u_stu", "act_photo", 10).ok)
    let fullResult = c2.signup("u_stu2", "act_photo", 11)
    checker.check("signup on a full activity is rejected",
        !fullResult.ok && fullResult.code == "full")
    checker.check("full activity keeps its capacity", c2.activeCount("act_photo") == 1)

    let c3 = CampusCore()
    checker.check("signup before window is rejected",
        c3.signup("u_stu", "act_prog", -1).code == "not_started")
    checker.check("signup after deadline is rejected",
        c3.signup("u_stu", "act_prog", 101).code == "closed")
    checker.check("future activity cannot be joined early",
        c3.signup("u_stu", "act_future", 10).code == "not_started")
    checker.check("non-student signup is denied",
        c3.signup("u_leader", "act_prog", 10).code == "role_denied")
    let signedEarly = c3.signup("u_stu", "act_prog", 10)
    checker.check("setup for late-cancel case", signedEarly.ok)
    let lateCancel = c3.cancel("u_stu", "act_prog", 101)
    checker.check("cancel after deadline is rejected",
        !lateCancel.ok && lateCancel.code == "closed")
    checker.check("rejected late cancel leaves the signup active", c3.activeCount("act_prog") == 2)

    let c4 = CampusCore()
    checker.check("club leader can manage own activity", c4.canManage("u_leader", "act_prog"))
    checker.check("another club leader cannot manage it", !c4.canManage("u_other", "act_prog"))
    checker.check("student cannot manage a roster", !c4.canManage("u_stu", "act_prog"))
    let denied = c4.createActivity("u_stu", "Night Run", "East Track", 20, 10)
    checker.check("student cannot publish an activity", !denied.ok && denied.code == "role_denied")
    let published = c4.createActivity("u_leader", "Night Run", "East Track", 20, 10)
    checker.check("club leader can publish an activity", published.ok && published.code == "created")
    let newActivityId = c4.lastCreatedActivityId
    checker.check("publisher can manage the new activity", c4.canManage("u_leader", newActivityId))
    checker.check("other leader cannot manage the new activity", !c4.canManage("u_other", newActivityId))
    checker.check("student can sign up for the newly published activity",
        c4.signup("u_stu", newActivityId, 11).ok)
    checker.check("new activity roster has one active signup", c4.activeCount(newActivityId) == 1)
    checker.check("invalid capacity is rejected",
        c4.createActivity("u_leader", "Bad Capacity", "Here", 0, 12).code == "capacity_invalid")
    checker.check("empty title is rejected",
        c4.createActivity("u_leader", "", "Here", 5, 12).code == "title_empty")

    let c5 = CampusCore()
    c5.signup("u_stu", "act_prog", 10)
    println("")
    println("Seed roster sample for act_prog: " + c5.rosterNames("act_prog"))
    println("Note: this is a reference-only in-memory CLI; the App uses cangjie_server.")
    println("")
    checker.report()
}

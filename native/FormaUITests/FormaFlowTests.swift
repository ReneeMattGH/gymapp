import XCTest

final class FormaFlowTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        // Lets a run target another backend (for example a short-TTL build on
        // a second port) through the launch environment, which is also how a
        // physical-device build is pointed at a LAN address.
        if let override = ProcessInfo.processInfo.environment["FORMA_TEST_API_URL"], !override.isEmpty {
            app.launchEnvironment["FORMA_API_URL"] = override
        }
        app.launch()
    }

    func testEmailOtpRegistrationWithDeliveredCode() throws {
        completeOnboardingIfNeeded()

        app.tabBars.buttons["Profile"].tap()
        openAccountSignedOut()

        guard backendIsReachable() else {
            throw XCTSkip("No backend answered at localhost:8787; the registration flow was not exercised.")
        }

        let suffix = String(UUID().uuidString.prefix(8)).lowercased()
        let email = "otp-uitest-\(suffix)@example.com"
        let password = "forma-uitest-\(suffix)"

        app.buttons["Create account"].firstMatch.tap()
        let nameField = app.textFields["How members see you"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 5))
        nameField.tap()
        nameField.typeText("OTP Tester")
        let emailField = app.textFields["you@example.com"]
        emailField.tap()
        emailField.typeText(email)
        let passwordField = app.secureTextFields["At least 10 characters"]
        enterPassword(password, into: passwordField)
        let submit = app.buttons.matching(NSPredicate(format: "label == %@", "Create account")).allElementsBoundByIndex.last
        submit?.tap()

        XCTAssertTrue(
            app.staticTexts["Check your inbox."].waitForExistence(timeout: 20),
            "Registration did not open the OTP screen"
        )
        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "•")).firstMatch.exists,
            "The OTP screen must mask the email address"
        )
        snap("40-otp-screen")

        let inbox = ProcessInfo.processInfo.environment["FORMA_TEST_OTP_INBOX"] ?? "http://127.0.0.1:2526/code"
        let code = try waitForOtpCode(inbox: inbox, email: email)
        let otpField = app.textFields["Six-digit verification code"].firstMatch
        XCTAssertTrue(otpField.waitForExistence(timeout: 5))
        otpField.tap()
        otpField.typeText(code)
        snap("41-otp-entered")
        app.buttons["Verify email"].firstMatch.tap()

        XCTAssertTrue(app.staticTexts["VERIFIED"].waitForExistence(timeout: 20), "The backend did not accept the delivered code")
        snap("42-otp-verified")

        // Verification state and tokens must survive a cold start.
        app.terminate()
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Profile"].waitForExistence(timeout: 20), "The app did not relaunch")
        app.tabBars.buttons["Profile"].tap()
        let restoredRow = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", email)).firstMatch
        scrollUntilHittable(restoredRow)
        XCTAssertTrue(restoredRow.waitForExistence(timeout: 20), "The verified account was not restored after relaunch")
        restoredRow.tap()
        XCTAssertTrue(app.staticTexts["VERIFIED"].waitForExistence(timeout: 15), "The restored session lost its verified state")
        snap("43-otp-verified-after-relaunch")
    }

    func testLocalProfileOnboardingWorkoutAndTabs() throws {
        completeOnboardingIfNeeded()

        let homeTab = app.tabBars.buttons["Home"]
        XCTAssertTrue(homeTab.waitForExistence(timeout: 10), "Main tabs did not appear")

        let tabNames = ["Home", "Workouts", "Community", "Progress", "Profile"]
        for (index, name) in tabNames.enumerated() {
            app.tabBars.buttons[name].tap()
            sleep(1)
            snap("1\(index)-tab-\(name.lowercased())")
        }

        app.tabBars.buttons["Workouts"].tap()
        startWorkout()
        sleep(2)
        snap("20-workout-active")

        let logSet = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Log set")).firstMatch
        scrollUntilHittable(logSet)
        logSet.tap()
        sleep(2)
        let resting = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Resting")).firstMatch
        XCTAssertTrue(resting.waitForExistence(timeout: 5), "Rest timer did not start after logging a set")
        snap("21-workout-set-logged")

        XCUIDevice.shared.press(.home)
        sleep(2)
        app.activate()
        sleep(2)
        XCTAssertTrue(app.buttons["Finish workout"].waitForExistence(timeout: 8), "Workout did not survive backgrounding")
        snap("21b-after-background")

        tapButton("Finish workout", timeout: 8)
        let confirmFinish = app.buttons["Finish & save"].firstMatch
        XCTAssertTrue(confirmFinish.waitForExistence(timeout: 5))
        confirmFinish.tap()

        let done = app.buttons["Done"]
        XCTAssertTrue(done.waitForExistence(timeout: 15), "Workout summary did not appear")
        snap("22-workout-summary")
        done.tap()

        app.tabBars.buttons["Progress"].tap()
        sleep(1)
        snap("23-progress-after-workout")

        app.tabBars.buttons["Community"].tap()
        sleep(2)
        let communityUnavailable = app.staticTexts.matching(
            NSPredicate(format: "label IN %@", ["Sign in to join the community", "Community needs the Forma backend"])
        ).firstMatch
        XCTAssertTrue(
            communityUnavailable.waitForExistence(timeout: 10),
            "Community must honestly explain why it is unavailable while signed out"
        )
        XCTAssertTrue(
            app.staticTexts["It does not create sample members, posts or messages to fill space."].exists,
            "Community must state that no sample data is generated"
        )
        sleep(1)
        snap("24-community-unavailable")

        app.tabBars.buttons["Profile"].tap()
        sleep(1)
        XCTAssertTrue(
            app.staticTexts["PROFILES"].waitForExistence(timeout: 8),
            "Local profiles section is missing"
        )
        XCTAssertTrue(
            app.staticTexts["Stored on this device"].exists,
            "Profile header must say data is stored on this device"
        )
        snap("24b-local-profiles")

        try verifyAccountScreen()

        let remindersRow = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Reminders")).firstMatch
        scrollUntilHittable(remindersRow)
        remindersRow.tap()

        let saveReminders = app.buttons["Save reminders"]
        XCTAssertTrue(saveReminders.waitForExistence(timeout: 8), "Reminders screen did not open")
        scrollUntilHittable(saveReminders)
        snap("25-reminders")
        saveReminders.tap()

        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow"]
        if allow.waitForExistence(timeout: 5) {
            allow.tap()
        }
        sleep(3)
        snap("26-reminders-result")

        app.navigationBars.buttons.firstMatch.tap()
        let healthRow = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Apple Health")).firstMatch
        scrollUntilHittable(healthRow)
        healthRow.tap()
        XCTAssertTrue(app.staticTexts["Optional context"].waitForExistence(timeout: 8), "Health screen did not open")
        snap("27-health")

        app.navigationBars.buttons.firstMatch.tap()
        app.tabBars.buttons["Workouts"].tap()
        sleep(1)
        // Finishing a workout can leave the workout-day screen pushed on this tab.
        let workoutsBack = app.navigationBars.buttons["BackButton"]
        if workoutsBack.exists {
            workoutsBack.tap()
            sleep(1)
        }
        let libraryRow = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Exercise library")).firstMatch
        scrollUntilHittable(libraryRow)
        libraryRow.tap()

        let searchField = app.textFields["Search exercises"]
        XCTAssertTrue(searchField.waitForExistence(timeout: 8), "Exercise library did not open")
        sleep(1)
        snap("28-library")
        searchField.tap()
        searchField.typeText("squat")
        sleep(1)
        app.swipeUp()
        let favourite = app.buttons["Add favourite"].firstMatch
        scrollUntilHittable(favourite)
        XCTAssertTrue(favourite.exists, "No exercise matched the search")
        favourite.tap()
        sleep(1)
        XCTAssertTrue(app.buttons["Remove favourite"].firstMatch.waitForExistence(timeout: 5), "Favourite did not toggle")
        snap("29-library-favourite")

        let exerciseRow = app.staticTexts["Barbell back squat"]
        scrollUntilHittable(exerciseRow)
        XCTAssertTrue(exerciseRow.exists, "No exercise matched the search")
        exerciseRow.tap()
        XCTAssertTrue(app.staticTexts["HOW TO PERFORM"].waitForExistence(timeout: 8), "Exercise detail did not open")
        sleep(1)
        snap("30-library-detail")
        app.navigationBars.buttons.firstMatch.tap()
        sleep(1)
        let libraryBack = app.navigationBars.buttons["BackButton"]
        if libraryBack.exists {
            libraryBack.tap()
            sleep(1)
        }

        let formCard = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Camera form check")).firstMatch
        scrollUntilHittable(formCard)
        XCTAssertTrue(formCard.exists, "Camera form check entry is missing from Workouts")
        formCard.tap()

        XCTAssertTrue(app.staticTexts["Check your form"].waitForExistence(timeout: 8), "Form analysis setup did not open")
        XCTAssertTrue(
            app.staticTexts["No camera is available on this device. The Simulator cannot test camera or pose analysis."].waitForExistence(timeout: 5),
            "Simulator camera unavailability was not explained honestly"
        )
        let startAnalysis = app.buttons["Start analysis"].firstMatch
        XCTAssertTrue(startAnalysis.exists, "Start analysis button is missing")
        XCTAssertFalse(startAnalysis.isEnabled, "Start analysis must be disabled when no camera exists")
        snap("33-form-analysis-setup")

        app.buttons["Close form analysis"].tap()
        sleep(1)

        app.terminate()
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Home"].waitForExistence(timeout: 20), "Profile and plan did not persist across relaunch")
        snap("31-relaunch-home")

        app.tabBars.buttons["Progress"].tap()
        sleep(1)
        XCTAssertFalse(app.staticTexts["Finish a session to start the chart."].exists, "Saved session is missing from progress charts")
        snap("32-relaunch-progress")
    }

    private struct PickedTime {
        var hour: String
        var minute: String
        var meridiem: String?
        var display: String
    }

    /// Adjusts the native wheel picker. A 12-hour device shows three wheels
    /// (hour, minute, AM/PM); a 24-hour device shows two.
    private func adjustWheels(hour: String, minute: String, meridiem: String?) {
        let wheels = app.pickerWheels
        XCTAssertGreaterThanOrEqual(wheels.count, 2, "Native time wheel picker is missing")
        scrollUntilHittable(wheels.element(boundBy: 0))
        let hourWheel = wheels.element(boundBy: 0)
        hourWheel.adjust(toPickerWheelValue: hour)
        let minuteWheel = wheels.element(boundBy: 1)
        let minuteNumber = Int(minute) ?? 0
        // The wheel accepts two-digit values "00" through "59".
        minuteWheel.adjust(toPickerWheelValue: String(format: "%02d", minuteNumber))
        if let meridiem, wheels.count >= 3 {
            let meridiemWheel = wheels.element(boundBy: 2)
            meridiemWheel.adjust(toPickerWheelValue: meridiem)
            XCTAssertEqual(meridiemWheel.value as? String, meridiem, "Could not select \(meridiem)")
        }
    }

    /// iOS may put a narrow no-break space before AM/PM, so compare on the
    /// digits plus meridiem prefix instead of a byte-exact label.
    private func waitForDisplayedTime(_ display: String, timeout: TimeInterval = 8) -> Bool {
        let parts = display.split(separator: " ")
        let timePart = parts.first.map(String.init) ?? display
        if parts.count > 1 {
            let meridiem = parts.dropFirst().joined(separator: " ")
            return app.staticTexts.matching(
                NSPredicate(format: "label CONTAINS %@ AND label CONTAINS[c] %@", timePart, meridiem)
            ).firstMatch.waitForExistence(timeout: timeout)
        }
        return app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", timePart)).firstMatch
            .waitForExistence(timeout: timeout)
    }

    /// Community → Add profile must open the account form with a visible back
    /// control, and the reminder time must use the native wheel picker with
    /// exact minute persistence and no duplicate notifications.
    func testAuthBackNavigationAndNativeTimePicker() throws {
        completeOnboardingIfNeeded(
            reminderHour: "7",
            reminderMinute: "43",
            meridiem: "AM",
            expectedReminderText: "7:43 AM"
        )

        app.tabBars.buttons["Community"].tap()
        let addProfile = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Add profile")).firstMatch
        XCTAssertTrue(addProfile.waitForExistence(timeout: 10), "Community is missing the Add profile entry point")
        scrollUntilHittable(addProfile)
        addProfile.tap()
        XCTAssertTrue(app.staticTexts["Forma account."].waitForExistence(timeout: 8), "Account screen did not open from Community")
        var back = app.navigationBars.buttons.firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 5) && back.isHittable, "Account screen has no visible back button")
        snap("50-account-from-community")

        app.buttons["Create account"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Forma account."].exists)
        XCTAssertTrue(back.exists && back.isHittable, "Back button disappeared after switching to Create account")
        app.buttons["Sign in"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Forma account."].exists)
        XCTAssertTrue(back.exists && back.isHittable, "Back button disappeared after switching to Sign in")
        back.tap()

        XCTAssertTrue(app.staticTexts["Sign in to join the community"].waitForExistence(timeout: 8), "Back did not return to Community")
        XCTAssertTrue(addProfile.waitForExistence(timeout: 5), "Community state was not preserved after returning")

        // The same edge-swipe gesture must also return from Account.
        scrollUntilHittable(addProfile)
        addProfile.tap()
        XCTAssertTrue(app.staticTexts["Forma account."].waitForExistence(timeout: 8), "Account screen did not reopen")
        let edgeStart = app.coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.5))
        let edgeEnd = app.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5))
        edgeStart.press(forDuration: 0.05, thenDragTo: edgeEnd)
        XCTAssertTrue(app.staticTexts["Sign in to join the community"].waitForExistence(timeout: 8), "Edge swipe did not return to Community")
        XCTAssertTrue(addProfile.waitForExistence(timeout: 5), "Community state was not preserved after edge swipe")

        // Profile hides its navigation bar; Account opened from its row must
        // still show a back button.
        app.tabBars.buttons["Profile"].tap()
        let accountRow = app.buttons.matching(
            NSPredicate(format: "label CONTAINS %@ OR label CONTAINS %@", "Connect account", "Signed in")
        ).firstMatch
        scrollUntilHittable(accountRow)
        XCTAssertTrue(accountRow.waitForExistence(timeout: 8), "The account row is missing from Profile")
        accountRow.tap()
        XCTAssertTrue(app.staticTexts["Forma account."].waitForExistence(timeout: 8), "Account screen did not open from Profile")
        back = app.navigationBars.buttons.firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 5) && back.isHittable, "Account screen opened from Profile has no visible back button")
        back.tap()
        XCTAssertTrue(app.staticTexts["PROFILES"].waitForExistence(timeout: 8), "Back did not return to Profile")

        let remindersRow = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Reminders")).firstMatch
        scrollUntilHittable(remindersRow)
        remindersRow.tap()
        XCTAssertTrue(waitForDisplayedTime("7:43"), "Reminders did not restore the onboarding time")
        snap("51-reminders-wheel")

        let sequence = [
            PickedTime(hour: "5", minute: "07", meridiem: "AM", display: "5:07 AM"),
            PickedTime(hour: "12", minute: "00", meridiem: "PM", display: "12:00 PM"),
            PickedTime(hour: "3", minute: "26", meridiem: "PM", display: "3:26 PM"),
            PickedTime(hour: "11", minute: "59", meridiem: "PM", display: "11:59 PM"),
        ]
        var expectedPending: String?
        for time in sequence {
            adjustWheels(hour: time.hour, minute: time.minute, meridiem: time.meridiem)
            let save = app.buttons["Save reminders"]
            scrollUntilHittable(save)
            save.tap()
            let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
            let allow = springboard.buttons["Allow"]
            if allow.waitForExistence(timeout: 3) { allow.tap() }
            XCTAssertTrue(waitForDisplayedTime(time.display), "Picker did not keep \(time.display)")
            let countLabel = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "currently scheduled")).firstMatch
            XCTAssertTrue(countLabel.waitForExistence(timeout: 8), "The scheduled reminder count is missing")
            if let expectedPending {
                XCTAssertEqual(countLabel.label, expectedPending, "Saving \(time.display) changed the number of scheduled reminders")
            } else {
                expectedPending = countLabel.label
            }
            snap("52-reminder-\(time.hour)-\(time.minute)")
            scrollPage(up: false)
            scrollPage(up: false)
        }

        app.terminate()
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Profile"].waitForExistence(timeout: 20), "The app did not relaunch")
        app.tabBars.buttons["Profile"].tap()
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Reminders")).firstMatch
        scrollUntilHittable(row)
        row.tap()
        XCTAssertTrue(waitForDisplayedTime("11:59"), "Saved reminder time was lost after relaunch")
        if let expectedPending {
            let countLabel = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "currently scheduled")).firstMatch
            XCTAssertTrue(countLabel.waitForExistence(timeout: 8), "The scheduled reminder count is missing after relaunch")
            XCTAssertEqual(countLabel.label, expectedPending, "Relaunch changed the scheduled reminder count")
        }
        snap("53-reminders-after-relaunch")
    }

    /// Opens the remote Account screen. With the dev backend at
    /// http://localhost:8787 running, it also creates and deletes a real
    /// account through the UI. Completing the flow needs a real delivered code
    /// from the local SMTP sink's inbox (127.0.0.1:2526) or an endpoint passed
    /// as FORMA_TEST_OTP_INBOX; without either it stops with a skip rather than
    /// pretending the account was verified.
    private func verifyAccountScreen() throws {
        openAccountSignedOut()

        XCTAssertTrue(app.staticTexts["Forma account."].waitForExistence(timeout: 8), "Account screen did not open")
        snap("24c-account-signed-out")
        XCTAssertTrue(app.buttons["Create account"].firstMatch.exists, "Create account option is missing")

        guard backendIsReachable() else {
            print("Backend not reachable at localhost:8787; the account form was not submitted.")
            app.navigationBars.buttons.firstMatch.tap()
            return
        }

        let suffix = String(UUID().uuidString.prefix(8)).lowercased()
        let email = "uitest-\(suffix)@example.com"
        let password = "forma-uitest-\(suffix)"

        app.buttons["Create account"].firstMatch.tap()
        let nameField = app.textFields["How members see you"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 5))
        nameField.tap()
        nameField.typeText("UI Tester")

        let emailField = app.textFields["you@example.com"]
        emailField.tap()
        emailField.typeText(email)

        let passwordField = app.secureTextFields["At least 10 characters"]
        enterPassword(password, into: passwordField)

        let submit = app.buttons.matching(NSPredicate(format: "label == %@", "Create account")).allElementsBoundByIndex.last
        XCTAssertNotNil(submit, "Create account submit button is missing")
        submit?.tap()

        XCTAssertTrue(
            app.staticTexts["Check your inbox."].waitForExistence(timeout: 20),
            "A real registration did not open the email verification step: \(email)"
        )
        snap("24d-account-otp-screen")
        XCTAssertTrue(
            app.staticTexts["Verify email"].exists || app.buttons["Verify email"].exists,
            "The OTP screen is missing its verify action"
        )

        let inbox = ProcessInfo.processInfo.environment["FORMA_TEST_OTP_INBOX"] ?? "http://127.0.0.1:2526/code"
        let code = try waitForOtpCode(inbox: inbox, email: email)
        let otpField = app.textFields["Six-digit verification code"].firstMatch
        XCTAssertTrue(otpField.waitForExistence(timeout: 5), "The six-digit code field is missing")
        otpField.tap()
        otpField.typeText(code)
        app.buttons["Verify email"].firstMatch.tap()

        XCTAssertTrue(app.staticTexts["VERIFIED"].waitForExistence(timeout: 20), "The real backend did not confirm the emailed code: \(email)")
        XCTAssertTrue(app.staticTexts[email].exists, "The verified account email is missing")
        snap("24d1-account-verified")

        let signOut = app.buttons["Sign out"]
        scrollUntilHittable(signOut)
        signOut.tap()
        if app.staticTexts["Sign out of this account?"].waitForExistence(timeout: 4) {
            app.sheets.buttons["Sign out"].firstMatch.tap()
        }
        XCTAssertTrue(app.buttons["Sign in"].firstMatch.waitForExistence(timeout: 10), "Signing out did not return to the signed-out form")
        app.swipeDown()
        app.swipeDown()

        let signInChip = app.buttons["Sign in"].firstMatch
        XCTAssertTrue(signInChip.waitForExistence(timeout: 5))
        signInChip.tap()

        let signInEmail = app.textFields["you@example.com"]
        XCTAssertTrue(signInEmail.waitForExistence(timeout: 5))
        XCTAssertEqual(signInEmail.value as? String, email, "The email field should still hold the account address after signing out")
        let signInPassword = app.secureTextFields["Your password"]
        signInPassword.tap()
        signInPassword.typeText(password)
        let signIn = app.buttons.matching(NSPredicate(format: "label == %@", "Sign in")).allElementsBoundByIndex.last
        XCTAssertNotNil(signIn, "Sign in submit button is missing")
        signIn?.tap()
        XCTAssertTrue(app.staticTexts["VERIFIED"].waitForExistence(timeout: 15), "Signing back in with the real password failed: \(email)")
        snap("24e-account-signed-in-again")

        // A cold start must restore the account from Keychain tokens through
        // /auth/me, not ask the member to sign in again.
        app.terminate()
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Profile"].waitForExistence(timeout: 20), "The app did not relaunch")
        app.tabBars.buttons["Profile"].tap()
        let restoredRow = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", email)).firstMatch
        XCTAssertTrue(restoredRow.waitForExistence(timeout: 20), "The account row did not show the restored session")
        restoredRow.tap()
        XCTAssertTrue(
            app.staticTexts[email].waitForExistence(timeout: 20),
            "The signed-in account was not restored from the Keychain after relaunch"
        )
        snap("24e1-account-restored")
        app.navigationBars.buttons.firstMatch.tap()
        sleep(1)

        verifyLiveCommunity()

        // verifyLiveCommunity returns to the Profile root, so reopen the account.
        let deleteAccountRow = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", email)).firstMatch
        scrollUntilHittable(deleteAccountRow)
        deleteAccountRow.tap()
        XCTAssertTrue(app.staticTexts["Forma account."].waitForExistence(timeout: 8), "The account screen did not reopen")

        let deleteButton = app.buttons["Delete account"]
        scrollUntilHittable(deleteButton)
        deleteButton.tap()
        let deletePassword = app.secureTextFields["Account password"]
        XCTAssertTrue(deletePassword.waitForExistence(timeout: 5))
        deletePassword.tap()
        deletePassword.typeText(password)
        let confirmDelete = app.buttons["Delete account permanently"]
        scrollUntilHittable(confirmDelete)
        confirmDelete.tap()

        XCTAssertTrue(app.buttons["Sign in"].firstMatch.waitForExistence(timeout: 15), "Deleting the account did not return to the signed-out form")
        snap("24f-account-deleted")

        app.tabBars.buttons["Community"].tap()
        XCTAssertTrue(
            app.staticTexts["Sign in to join the community"].waitForExistence(timeout: 15),
            "Community should return to the signed-out notice after the account is deleted"
        )
        snap("24g-community-signed-out")
        app.tabBars.buttons["Profile"].tap()
        sleep(1)

        app.navigationBars.buttons.firstMatch.tap()
        sleep(1)
    }

    /// With a real signed-in account, Community must render the live bootstrap
    /// from the backend instead of the unavailable notice.
    private func verifyLiveCommunity() {
        app.tabBars.buttons["Community"].tap()
        XCTAssertTrue(
            app.staticTexts["Train together."].waitForExistence(timeout: 20),
            "Signed-in Community did not load from the backend"
        )
        XCTAssertTrue(
            app.staticTexts["Create your community profile"].waitForExistence(timeout: 10),
            "A new account should be asked to create a community profile"
        )
        let placeCard = app.staticTexts.matching(
            NSPredicate(format: "label IN %@", ["No gym or area yet", "Area-only selection. No gym chosen."])
        ).firstMatch
        XCTAssertTrue(placeCard.waitForExistence(timeout: 10), "Community must show the member's gym or area selection")
        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@", "at your gym")).firstMatch.exists,
            "Community statistics are missing"
        )
        sleep(1)
        snap("24e2-community-live")

        app.buttons["Set up profile"].firstMatch.tap()
        XCTAssertTrue(
            app.navigationBars["Create profile"].waitForExistence(timeout: 8),
            "Community profile editor did not open"
        )
        snap("24e3-community-profile-editor")
        app.navigationBars.buttons.firstMatch.tap()
        sleep(1)

        verifyGymSelection()
        verifyCommunityPrivacy()
        verifyGlobalDiscovery()

        app.tabBars.buttons["Profile"].tap()
        sleep(1)
    }

    /// Opens gym selection from Community, submits a real missing gym through
    /// the manual form, then chooses it from worldwide search. The gym name is
    /// a verified OpenStreetMap entry for Chennai rather than invented data.
    private func verifyGymSelection() {
        let choose = app.buttons["Choose"].firstMatch
        XCTAssertTrue(choose.waitForExistence(timeout: 8), "The gym selection button is missing")
        XCTAssertTrue(choose.isHittable, "The gym selection button is not tappable")
        choose.tap()
        if !app.navigationBars["Gyms"].waitForExistence(timeout: 5) {
            choose.tap()
        }
        XCTAssertTrue(app.navigationBars["Gyms"].waitForExistence(timeout: 8), "Gym selection did not open")
        XCTAssertTrue(app.buttons["Near me"].exists, "Near-me gym mode is missing")
        XCTAssertTrue(app.buttons["Search"].exists, "Worldwide gym search mode is missing")
        XCTAssertTrue(app.buttons["Manual"].exists, "Manual gym mode is missing")
        snap("24e4-gym-selection")

        app.buttons["Manual"].tap()
        let nameField = app.textFields["e.g. Fitness District"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 5))
        nameField.tap()
        nameField.typeText("Penguin Sports Academy")
        let cityField = app.textFields["e.g. Chennai"]
        cityField.tap()
        cityField.typeText("Chennai")
        let countryField = app.textFields["e.g. India"]
        countryField.tap()
        countryField.typeText("India")

        let submitGym = app.buttons["Submit gym request"]
        scrollUntilHittable(submitGym)
        submitGym.tap()
        let requestResult = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@ OR label CONTAINS %@", "visible in your search", "already exists")
        ).firstMatch
        XCTAssertTrue(
            requestResult.waitForExistence(timeout: 15),
            "Submitting a gym did not produce a real server result"
        )
        snap("24e5-gym-requested")

        app.buttons["Search"].tap()
        let gymQuery = app.textFields["Gym name, area or postcode"]
        XCTAssertTrue(gymQuery.waitForExistence(timeout: 5))
        gymQuery.tap()
        gymQuery.typeText("Penguin")
        XCTAssertTrue(
            app.staticTexts["Penguin Sports Academy"].waitForExistence(timeout: 15),
            "Worldwide search did not find the submitted gym"
        )
        let chooseGym = app.buttons["Choose"].firstMatch
        XCTAssertTrue(chooseGym.waitForExistence(timeout: 5), "The gym could not be chosen")
        chooseGym.tap()
        XCTAssertTrue(
            app.staticTexts["PRIMARY"].waitForExistence(timeout: 15),
            "Choosing a gym did not create a primary membership"
        )
        snap("24e6-gym-primary")

        app.navigationBars.buttons.firstMatch.tap()
        sleep(1)
        XCTAssertTrue(
            app.staticTexts["Penguin Sports Academy"].waitForExistence(timeout: 8),
            "The chosen gym is not shown on the Community home screen"
        )
    }

    /// New privacy controls must be visible and save through the real backend.
    private func verifyCommunityPrivacy() {
        let settings = app.buttons["Community settings"].firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 8), "Community settings entry is missing")
        settings.tap()

        XCTAssertTrue(app.navigationBars["Community settings"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["Show my city"].waitForExistence(timeout: 8), "City visibility setting is missing")
        XCTAssertTrue(app.staticTexts["Show my country"].exists, "Country visibility setting is missing")
        XCTAssertTrue(app.staticTexts["Discoverable worldwide"].exists, "Global discovery setting is missing")
        snap("24e7-community-privacy")

        let save = app.buttons["Save settings"]
        scrollUntilHittable(save)
        save.tap()
        XCTAssertTrue(app.staticTexts["Settings saved."].waitForExistence(timeout: 10), "Saving privacy settings failed")
        app.navigationBars.buttons.firstMatch.tap()
        sleep(1)
    }

    /// Global discovery must be reachable without sharing a gym, with working
    /// country and city filters.
    private func verifyGlobalDiscovery() {
        let discover = app.buttons["Discover"].firstMatch
        XCTAssertTrue(discover.waitForExistence(timeout: 8), "The Discover section is missing")
        discover.tap()

        XCTAssertTrue(app.buttons["Region"].firstMatch.exists, "The Region discovery scope is missing")
        XCTAssertTrue(app.buttons["Global"].firstMatch.exists, "The Global discovery scope is missing")
        // The scope chips scroll horizontally; drag from a visible chip so the
        // offscreen Global chip has a valid frame to tap.
        let cityChip = app.buttons["City"].firstMatch
        let dragStart = cityChip.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        dragStart.press(forDuration: 0.05, thenDragTo: dragStart.withOffset(CGVector(dx: -280, dy: 0)))
        let global = app.buttons["Global"].firstMatch
        global.tap()
        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Discoverable members anywhere"))
                .firstMatch.waitForExistence(timeout: 8),
            "Global discovery did not describe worldwide matching"
        )
        XCTAssertTrue(app.textFields["e.g. India or IN"].exists, "Country filter is missing from discovery")
        XCTAssertTrue(app.textFields["e.g. Chennai"].exists, "City filter is missing from discovery")
        snap("24e8-global-discovery")
    }

    /// Cross-platform parity check. Skips unless an existing account is passed
    /// with TEST_RUNNER_FORMA_TEST_ACCOUNT_EMAIL / _PASSWORD. Signs in on iOS
    /// with an account created on Android, verifies the same profile, gym and
    /// conversation appear, then edits the display name when
    /// TEST_RUNNER_FORMA_TEST_UPDATED_NAME is set so the Android client can be
    /// checked for the realtime update.
    func testCrossPlatformSignInAndCommunityParity() throws {
        let env = ProcessInfo.processInfo.environment
        guard let email = env["FORMA_TEST_ACCOUNT_EMAIL"], !email.isEmpty,
              let password = env["FORMA_TEST_ACCOUNT_PASSWORD"], !password.isEmpty else {
            throw XCTSkip("Set FORMA_TEST_ACCOUNT_EMAIL and FORMA_TEST_ACCOUNT_PASSWORD to run the cross-platform test.")
        }
        let displayName = env["FORMA_TEST_ACCOUNT_NAME"] ?? "Android Member"
        let username = env["FORMA_TEST_ACCOUNT_USERNAME"] ?? "phase16primary"
        let otherMember = env["FORMA_TEST_OTHER_MEMBER"] ?? "Second Member"
        let updatedName = env["FORMA_TEST_UPDATED_NAME"] ?? ""

        completeOnboardingIfNeeded()
        app.tabBars.buttons["Profile"].tap()
        openAccountSignedOut()

        guard backendIsReachable() else {
            throw XCTSkip("No backend answered; the cross-platform check was not run.")
        }

        let emailField = app.textFields["you@example.com"]
        XCTAssertTrue(emailField.waitForExistence(timeout: 8), "Sign-in form did not appear")
        emailField.tap()
        if let current = emailField.value as? String, current != "you@example.com", !current.isEmpty {
            emailField.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count + 4))
        }
        emailField.typeText(email)
        let passwordField = app.secureTextFields["Your password"]
        XCTAssertTrue(passwordField.waitForExistence(timeout: 5), "Password field is missing")
        passwordField.tap()
        passwordField.typeText(password)
        let submit = app.buttons.matching(NSPredicate(format: "label == %@", "Sign in")).allElementsBoundByIndex.last
        XCTAssertNotNil(submit, "Sign in submit button is missing")
        submit?.tap()
        XCTAssertTrue(
            app.staticTexts["VERIFIED"].waitForExistence(timeout: 25),
            "Signing in on iOS with the Android-created account failed"
        )
        snap("60-cross-platform-signed-in")
        app.navigationBars.buttons.firstMatch.tap()
        sleep(1)

        app.tabBars.buttons["Community"].tap()
        XCTAssertTrue(
            app.staticTexts["Train together."].waitForExistence(timeout: 20),
            "Community did not load for the shared account"
        )
        XCTAssertTrue(
            app.staticTexts["Phase 16 Fitness"].waitForExistence(timeout: 15),
            "The gym chosen on Android is missing on iOS"
        )
        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Members who picked the same gym"))
                .firstMatch.waitForExistence(timeout: 10),
            "Community statistics are missing"
        )
        snap("61-cross-platform-community")

        app.buttons["Messages"].firstMatch.tap()
        XCTAssertTrue(
            app.staticTexts[otherMember].waitForExistence(timeout: 15),
            "The Android conversation partner is missing on iOS"
        )
        snap("62-cross-platform-messages")
        app.staticTexts[otherMember].firstMatch.tap()
        XCTAssertTrue(
            app.staticTexts["Hello from Android"].waitForExistence(timeout: 15),
            "Messages sent on Android are missing in the iOS thread"
        )
        XCTAssertTrue(app.staticTexts["Reply from second account"].exists, "Replies are missing in the iOS thread")
        snap("63-cross-platform-thread")
        app.navigationBars.buttons.firstMatch.tap()
        sleep(1)

        let settings = app.buttons["Community settings"].firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 8), "Community settings entry is missing")
        settings.tap()
        XCTAssertTrue(app.navigationBars["Community settings"].waitForExistence(timeout: 8))
        XCTAssertTrue(
            app.staticTexts[displayName].waitForExistence(timeout: 10),
            "The profile display name set on Android is missing on iOS"
        )
        XCTAssertTrue(app.staticTexts["@\(username)"].exists, "The username set on Android is missing on iOS")
        snap("64-cross-platform-profile")

        if !updatedName.isEmpty {
            app.buttons["Edit profile"].firstMatch.tap()
            XCTAssertTrue(app.navigationBars["Edit profile"].waitForExistence(timeout: 8), "Profile editor did not open")
            let nameField = app.textFields["How members see your name"]
            XCTAssertTrue(nameField.waitForExistence(timeout: 5), "Display name field did not load on iOS")
            XCTAssertEqual(nameField.value as? String, displayName, "Display name field did not load the Android value")
            nameField.tap()
            nameField.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: displayName.count + 4))
            nameField.typeText(updatedName)
            let save = app.buttons["Save profile"]
            scrollUntilHittable(save)
            save.tap()
            XCTAssertTrue(
                app.staticTexts[updatedName].waitForExistence(timeout: 15),
                "The iOS profile edit did not save"
            )
            snap("65-cross-platform-profile-updated")
        }
        app.navigationBars.buttons.firstMatch.tap()
        sleep(1)
    }

    /// Live two-device check. Signs in on iOS while an Android emulator
    /// (signed in as another real account) drives the other side. Skips unless
    /// TEST_RUNNER_FORMA_TEST_ACCOUNT_EMAIL / _PASSWORD are provided through
    /// the scheme environment.
    func testRealtimeCrossPlatformExchange() throws {
        let env = ProcessInfo.processInfo.environment
        guard let email = env["FORMA_TEST_ACCOUNT_EMAIL"], !email.isEmpty,
              let password = env["FORMA_TEST_ACCOUNT_PASSWORD"], !password.isEmpty else {
            throw XCTSkip("Set FORMA_TEST_ACCOUNT_EMAIL and FORMA_TEST_ACCOUNT_PASSWORD to run the live realtime test.")
        }
        let otherMember = env["FORMA_TEST_OTHER_MEMBER"] ?? "Final Android B"
        let androidMessage = env["FORMA_TEST_ANDROID_MESSAGE"] ?? "Android realtime one"
        let iosReply = env["FORMA_TEST_IOS_REPLY"] ?? "iOS realtime reply one"
        let reconnectMessage = env["FORMA_TEST_RECONNECT_MESSAGE"] ?? "Android after reconnect"
        let updatedName = env["FORMA_TEST_UPDATED_NAME"] ?? "Final iOS A Renamed"

        completeOnboardingIfNeeded()
        app.tabBars.buttons["Profile"].tap()
        openAccountSignedOut()
        guard backendIsReachable() else {
            throw XCTSkip("No backend answered; the live realtime check was not run.")
        }

        let emailField = app.textFields["you@example.com"]
        XCTAssertTrue(emailField.waitForExistence(timeout: 8), "Sign-in form did not appear")
        emailField.tap()
        if let current = emailField.value as? String, current != "you@example.com", !current.isEmpty {
            emailField.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count + 4))
        }
        emailField.typeText(email)
        let passwordField = app.secureTextFields["Your password"]
        XCTAssertTrue(passwordField.waitForExistence(timeout: 5), "Password field is missing")
        passwordField.tap()
        passwordField.typeText(password)
        let submit = app.buttons.matching(NSPredicate(format: "label == %@", "Sign in")).allElementsBoundByIndex.last
        XCTAssertNotNil(submit, "Sign in submit button is missing")
        submit?.tap()
        XCTAssertTrue(app.staticTexts["VERIFIED"].waitForExistence(timeout: 25), "Sign in on iOS failed")
        snap("70-live-ios-signed-in")
        app.navigationBars.buttons.firstMatch.tap()
        sleep(1)

        app.tabBars.buttons["Community"].tap()
        XCTAssertTrue(app.staticTexts["Train together."].waitForExistence(timeout: 20), "Community did not load")
        XCTAssertFalse(app.buttons["Accept"].firstMatch.exists, "There should be no incoming request before Android sends one")
        snap("71-live-community-home")

        // The Android emulator sends a connection request while this screen is
        // open; it must appear without any manual refresh.
        let accept = app.buttons["Accept"].firstMatch
        XCTAssertTrue(
            accept.waitForExistence(timeout: 150),
            "The connection request sent from Android never arrived over realtime on iOS"
        )
        XCTAssertTrue(app.staticTexts[otherMember].waitForExistence(timeout: 5), "The requester name is missing")
        snap("72-live-incoming-request")
        accept.tap()
        let connections = app.buttons["Connections"].firstMatch
        XCTAssertTrue(connections.waitForExistence(timeout: 10))
        connections.tap()
        XCTAssertTrue(
            app.staticTexts[otherMember].waitForExistence(timeout: 30),
            "The accepted connection is missing on iOS"
        )
        snap("73-live-ios-connections")

        let messages = app.buttons["Messages"].firstMatch
        XCTAssertTrue(messages.waitForExistence(timeout: 8))
        messages.tap()
        XCTAssertTrue(app.staticTexts[otherMember].waitForExistence(timeout: 15), "The conversation row is missing")
        app.staticTexts[otherMember].firstMatch.tap()
        let textField = app.textFields["Message…"]
        let textView = app.textViews["Message…"]
        XCTAssertTrue(
            textField.waitForExistence(timeout: 10) || textView.exists,
            "The message composer did not open"
        )
        snap("74-live-thread-open")

        // Message written on Android while the iOS thread is open.
        XCTAssertTrue(
            app.staticTexts[androidMessage].waitForExistence(timeout: 150),
            "The message sent from Android did not arrive over realtime on iOS"
        )
        snap("75-live-android-message-received")

        // Reply from iOS; Android verifies its own realtime receipt externally.
        let composer = textField.waitForExistence(timeout: 2) ? textField : textView
        composer.tap()
        composer.typeText(iosReply)
        let send = app.buttons["Send message"].firstMatch
        XCTAssertTrue(send.waitForExistence(timeout: 5), "The send button is missing")
        send.tap()
        XCTAssertTrue(app.staticTexts[iosReply].waitForExistence(timeout: 15), "The iOS reply did not appear")
        XCTAssertEqual(app.staticTexts.matching(identifier: iosReply).count, 1, "The iOS reply was shown twice")
        snap("76-live-ios-reply-sent")

        // The backend is stopped and restarted externally; Android then sends
        // another message. Receiving it here proves iOS reconnected cleanly
        // without duplicating earlier messages.
        XCTAssertTrue(
            app.staticTexts[reconnectMessage].waitForExistence(timeout: 150),
            "The post-reconnect message sent from Android did not arrive on iOS"
        )
        XCTAssertEqual(app.staticTexts.matching(identifier: reconnectMessage).count, 1, "The reconnect message was shown twice")
        XCTAssertEqual(app.staticTexts.matching(identifier: androidMessage).count, 1, "An earlier message was duplicated")
        XCTAssertEqual(app.staticTexts.matching(identifier: iosReply).count, 1, "The iOS reply was duplicated")
        snap("77-live-after-reconnect")
        app.navigationBars.buttons.firstMatch.tap()
        sleep(1)

        // Profile edit on iOS must reach the Android Connections list live.
        let settings = app.buttons["Community settings"].firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 8), "Community settings entry is missing")
        settings.tap()
        XCTAssertTrue(app.navigationBars["Community settings"].waitForExistence(timeout: 8))
        let edit = app.buttons["Edit profile"].firstMatch
        XCTAssertTrue(edit.waitForExistence(timeout: 8), "Edit profile entry is missing")
        edit.tap()
        XCTAssertTrue(app.navigationBars["Edit profile"].waitForExistence(timeout: 8), "Profile editor did not open")
        let nameField = app.textFields["How members see your name"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 5))
        nameField.tap()
        let existing = (nameField.value as? String) ?? ""
        nameField.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: existing.count + 4))
        nameField.typeText(updatedName)
        let save = app.buttons["Save profile"]
        scrollUntilHittable(save)
        save.tap()
        XCTAssertTrue(app.staticTexts[updatedName].waitForExistence(timeout: 15), "The profile edit did not save on iOS")
        snap("78-live-ios-profile-updated")
        app.navigationBars.buttons.firstMatch.tap()
        sleep(1)
        // Keep the socket alive while Android verifies the profile broadcast.
        Thread.sleep(forTimeInterval: 40)
    }

    private func backendIsReachable() -> Bool {
        let origin = ProcessInfo.processInfo.environment["FORMA_TEST_API_URL"] ?? "http://localhost:8787"
        guard let url = URL(string: origin.hasSuffix("/") ? origin + "health" : origin + "/health") else { return false }
        var request = URLRequest(url: url)
        request.timeoutInterval = 3
        var reachable = false
        let semaphore = DispatchSemaphore(value: 0)
        URLSession.shared.dataTask(with: request) { _, response, _ in
            reachable = (response as? HTTPURLResponse)?.statusCode == 200
            semaphore.signal()
        }.resume()
        _ = semaphore.wait(timeout: .now() + 5)
        return reachable
    }

    private func waitForOtpCode(inbox: String, email: String) throws -> String {
        let encoded = email.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? email
        let separator = inbox.contains("?") ? "&" : "?"
        guard let url = URL(string: "\(inbox)\(separator)to=\(encoded)") else {
            throw XCTSkip("FORMA_TEST_OTP_INBOX is not a valid URL.")
        }
        let deadline = Date().addingTimeInterval(20)
        while Date() < deadline {
            var request = URLRequest(url: url)
            request.timeoutInterval = 3
            var code: String?
            let semaphore = DispatchSemaphore(value: 0)
            URLSession.shared.dataTask(with: request) { data, response, _ in
                if (response as? HTTPURLResponse)?.statusCode == 200,
                   let data,
                   let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                    code = json["code"] as? String
                }
                semaphore.signal()
            }.resume()
            _ = semaphore.wait(timeout: .now() + 5)
            if let code, code.count == 6 { return code }
            Thread.sleep(forTimeInterval: 1)
        }
        throw XCTSkip("No delivered OTP arrived at the test inbox for \(email); nothing was verified.")
    }

    private func startWorkout() {
        let today = app.buttons["Start today's session"]
        if today.waitForExistence(timeout: 5), today.isHittable {
            today.tap()
            return
        }
        let dayRow = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "exercises ·")).firstMatch
        scrollUntilHittable(dayRow)
        XCTAssertTrue(dayRow.exists, "No training day was available to open")
        dayRow.tap()
        tapButton("Start workout")
    }

    private func tapButton(_ label: String, timeout: TimeInterval = 8) {
        let button = app.buttons[label].firstMatch
        if !button.waitForExistence(timeout: timeout) {
            scrollUntilHittable(button)
        } else if !button.isHittable {
            scrollUntilHittable(button)
        }
        XCTAssertTrue(button.exists && button.isHittable, "Button \(label) was not tappable")
        button.tap()
    }

    /// Finishes onboarding on a fresh install, or waits for the main tabs when
    /// a previous run already created the on-device profile.
    private func completeOnboardingIfNeeded(
        reminderHour: String? = nil,
        reminderMinute: String? = nil,
        meridiem: String? = nil,
        expectedReminderText: String? = nil
    ) {
        let nameField = app.textFields["What should we call you?"]
        guard nameField.waitForExistence(timeout: 25) else {
            XCTAssertTrue(app.tabBars.buttons["Home"].waitForExistence(timeout: 20), "Neither onboarding nor the main app appeared")
            return
        }
        snap("01-onboarding-about")
        nameField.tap()
        nameField.typeText("Matt")

        tapButton("Continue")
        settle()
        snap("03-onboarding-experience")
        tapButton("Continue")
        settle()
        snap("04-onboarding-direction")
        tapButton("Continue")
        settle()
        snap("05-onboarding-schedule")
        tapButton("Continue")
        settle()
        snap("06-onboarding-equipment")
        tapButton("Continue")
        settle()
        snap("07-onboarding-preferences")
        if let reminderHour, let reminderMinute {
            adjustWheels(hour: reminderHour, minute: reminderMinute, meridiem: meridiem)
        }
        // Signed-in accounts see an extra Community step before the review.
        advanceOnboardingIfNeeded()
        snap("08-onboarding-community")
        advanceOnboardingIfNeeded()
        snap("09-onboarding-review")
        if let expectedReminderText {
            let reviewReminder = app.staticTexts.matching(
                NSPredicate(format: "label CONTAINS %@", "\(expectedReminderText) on training days")
            ).firstMatch
            XCTAssertTrue(reviewReminder.waitForExistence(timeout: 5), "Onboarding review did not show \(expectedReminderText)")
        }

        tapButton("Build my plan", timeout: 10)
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allowNotifications = springboard.buttons["Allow"]
        if allowNotifications.waitForExistence(timeout: 10) {
            allowNotifications.tap()
        }
        let enter = app.buttons["Enter Forma"]
        XCTAssertTrue(enter.waitForExistence(timeout: 30), "Plan was not generated")
        snap("09-plan-ready")
        enter.tap()
    }

    /// Opens the Account screen from Profile and, because Keychain tokens can
    /// outlive an app reinstall on the Simulator, signs out any restored
    /// session so the signed-out form is visible. A restored but unverified
    /// session makes the app keep the OTP code entry in front of the user, so
    /// that state is cancelled before anything else.
    private func openAccountSignedOut() {
        let connect = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Connect account")).firstMatch
        let signedIn = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Signed in")).firstMatch
        let row = connect.waitForExistence(timeout: 5) ? connect : signedIn
        scrollUntilHittable(row)
        XCTAssertTrue(row.exists, "The Forma account row is missing from Profile")
        row.tap()

        if app.staticTexts["Check your inbox."].waitForExistence(timeout: 3) {
            app.buttons["Use a different email"].tap()
        }
        XCTAssertTrue(app.staticTexts["Forma account."].waitForExistence(timeout: 8), "Account screen did not open")

        let signOut = app.buttons["Sign out"]
        guard signOut.exists else { return }
        scrollUntilHittable(signOut)
        signOut.tap()
        if app.staticTexts["Sign out of this account?"].waitForExistence(timeout: 4) {
            app.sheets.buttons["Sign out"].firstMatch.tap()
        }
        XCTAssertTrue(app.buttons["Sign in"].firstMatch.waitForExistence(timeout: 10), "A restored session could not be signed out")
    }

    /// The Simulator offers to generate a strong password when a
    /// `.newPassword` field gains focus, and that sheet can swallow the typed
    /// characters. Dismiss it, refocus after it closes, and retry if the field
    /// stayed empty.
    private func enterPassword(_ password: String, into field: XCUIElement) {
        for _ in 0..<3 {
            field.tap()
            if dismissStrongPasswordSheet() {
                field.tap()
            }
            field.typeText(password)
            _ = dismissStrongPasswordSheet()
            if let entered = field.value as? String, !entered.isEmpty {
                return
            }
        }
        XCTFail("The password field stayed empty after three attempts")
    }

    @discardableResult
    private func dismissStrongPasswordSheet() -> Bool {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for close in [app.buttons["Close"], springboard.buttons["Close"]] {
            if close.waitForExistence(timeout: 2), close.isHittable {
                close.tap()
                return true
            }
        }
        return false
    }

    private func settle() {
        sleep(1)
    }

    /// The Community step exists only for signed-in accounts, so the number of
    /// onboarding steps differs between runs.
    private func advanceOnboardingIfNeeded() {
        let continueButton = app.buttons["Continue"].firstMatch
        if continueButton.waitForExistence(timeout: 3), continueButton.isHittable {
            continueButton.tap()
            settle()
        }
    }

    private func scrollUntilHittable(_ element: XCUIElement, maxSwipes: Int = 8) {
        var swipes = 0
        while !(element.exists && element.isHittable) && swipes < maxSwipes {
            scrollPage(up: true)
            swipes += 1
        }
    }

    /// Scrolls along the right edge so the drag never lands on a wheel picker
    /// and changes its value.
    private func scrollPage(up: Bool) {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.94, dy: up ? 0.78 : 0.3))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.94, dy: up ? 0.3 : 0.78))
        start.press(forDuration: 0.01, thenDragTo: end)
    }

    private func snap(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

}

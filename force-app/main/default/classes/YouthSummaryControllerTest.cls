/**
 * Tests for YouthSummaryController: every state of every panel (CLAUDE.md section 8, tests 1 to 22,
 * plus the late-evening session check from decision E). Like JUnit with a rolled-back transaction per test.
 */
@isTest
private class YouthSummaryControllerTest {
    static final String MENTORING = YouthSummaryController.MENTORING_PROGRAM;
    static final String STUDY_HALL = YouthSummaryController.STUDY_HALL_PROGRAM;
    static final String IN_PROGRESS = 'In Progress';

    @testSetup
    static void setup() {
        TestDataFactory.createReferenceData();
    }

    // ---------- helpers ----------

    private static Account youth(String firstName) {
        return TestDataFactory.createPerson(firstName, 'Testyouth', '555-0100');
    }

    private static ProgramEnrollment enrollInMentoring(Account person) {
        return TestDataFactory.enroll(person, MENTORING, IN_PROGRESS, Date.today().addDays(-200), Date.today().addDays(-200));
    }

    private static ProgramEnrollment enrollInStudyHall(Account person) {
        return TestDataFactory.enroll(person, STUDY_HALL, IN_PROGRESS, Date.today().addDays(-60), Date.today().addDays(-60));
    }

    /** A youth in One-to-One with an active mentor and one Completed meeting the given number of days ago. */
    private static YouthSummary.MentorPanel mentorPanelWithMeetingDaysAgo(String firstName, Integer daysAgo) {
        Account kid = youth(firstName);
        Account mentor = TestDataFactory.createPerson('Mentor' + firstName, 'Testmentor', '555-0200');
        ProgramEnrollment pe = enrollInMentoring(kid);
        TestDataFactory.relate(mentor, kid, TestDataFactory.MENTOR_MENTEE, true, Date.today().addDays(-200));
        BenefitAssignment ba = TestDataFactory.assign(pe, YouthSummaryController.MEETING_BENEFIT);
        insert TestDataFactory.meeting(ba, Date.today().addDays(-daysAgo), 1, 'Completed');
        return YouthSummaryController.getSummary(kid.Id).mentor;
    }

    // ---------- Household and guardians ----------

    @isTest
    static void householdWithGuardianAndSibling() { // test 1
        Account household = TestDataFactory.createHousehold('Testfamily (Oak St)');
        Account kid = youth('Ana');
        Account sister = youth('Bea');
        Account mother = TestDataFactory.createPerson('Carla', 'Testguardian', '555-0111');
        TestDataFactory.addMember(household, kid, 'Youth');
        TestDataFactory.addMember(household, sister, 'Youth');
        TestDataFactory.addMember(household, mother, 'Guardian');
        enrollInMentoring(kid);

        YouthSummary.HouseholdPanel panel = YouthSummaryController.getSummary(kid.Id).household;

        Assert.isTrue(panel.hasHousehold, 'The youth has a household');
        Assert.areEqual('Testfamily (Oak St)', panel.householdName, 'Household name keeps the street');
        Assert.isTrue(panel.hasGuardian, 'A guardian is on file');
        Assert.areEqual(1, panel.guardians.size(), 'One guardian');
        Assert.areEqual(mother.Name, panel.guardians[0].name, 'Guardian name');
        Assert.areEqual('555-0111', panel.guardians[0].phone, 'Guardian phone');
        Assert.areEqual(1, panel.otherMembers.size(), 'The sibling is listed, the youth is not');
        Assert.areEqual(sister.Name, panel.otherMembers[0].name, 'Sibling name');
        Assert.areEqual('Youth', panel.otherMembers[0].role, 'Sibling role tag');
    }

    @isTest
    static void householdWithTwoGuardians() { // test 2
        Account household = TestDataFactory.createHousehold('Testfamily');
        Account kid = youth('Ana');
        Account mother = TestDataFactory.createPerson('Carla', 'Testguardian', '555-0111');
        Account father = TestDataFactory.createPerson('Dario', 'Testguardian', '555-0112');
        TestDataFactory.addMember(household, kid, 'Youth');
        TestDataFactory.addMember(household, mother, 'Guardian');
        TestDataFactory.addMember(household, father, 'Guardian');
        enrollInMentoring(kid);

        YouthSummary.HouseholdPanel panel = YouthSummaryController.getSummary(kid.Id).household;

        Assert.areEqual(2, panel.guardians.size(), 'Both guardians are returned');
        Assert.isTrue(panel.otherMembers.isEmpty(), 'Guardians are not repeated as other members');
    }

    @isTest
    static void householdWithNoGuardian() { // test 3
        Account household = TestDataFactory.createHousehold('Testfamily');
        Account kid = youth('Ana');
        TestDataFactory.addMember(household, kid, 'Youth');
        enrollInMentoring(kid);

        YouthSummary.HouseholdPanel panel = YouthSummaryController.getSummary(kid.Id).household;

        Assert.isTrue(panel.hasHousehold, 'The household is shown');
        Assert.isFalse(panel.hasGuardian, '"No guardian on file" state');
        Assert.isTrue(panel.guardians.isEmpty(), 'No guardian returned');
    }

    @isTest
    static void personWithNoHousehold() { // test 4
        Account kid = youth('Ana');
        enrollInMentoring(kid);

        YouthSummary.HouseholdPanel panel = YouthSummaryController.getSummary(kid.Id).household;

        Assert.isFalse(panel.hasHousehold, '"No household on file" state');
        Assert.isNull(panel.householdName, 'No household name');
    }

    // ---------- Person tags ----------

    private static void setCheck(Account person, String status) {
        update new Account(Id = person.Id, Background_Check_Status__pc = status);
    }

    @isTest
    static void personTagsFromHouseholdRoleAndClearedCheck() {
        Account household = TestDataFactory.createHousehold('Testfamily');
        Account kid = youth('Ana');
        Account parent = TestDataFactory.createPerson('Carla', 'Testguardian', '555-0111');
        Account parentWhoMentors = TestDataFactory.createPerson('Dario', 'Testguardian', '555-0112');
        Account mentor = TestDataFactory.createPerson('Gina', 'Testmentor', '555-0200');
        TestDataFactory.addMember(household, kid, 'Youth');
        TestDataFactory.addMember(household, parent, 'Guardian');
        TestDataFactory.addMember(household, parentWhoMentors, 'Guardian');
        setCheck(parentWhoMentors, 'Cleared');
        setCheck(mentor, 'Cleared');

        Assert.areEqual(new List<String>{ 'Youth' }, YouthSummaryController.getSummary(kid.Id).personTags, 'Youth');
        Assert.areEqual(new List<String>{ 'Guardian' }, YouthSummaryController.getSummary(parent.Id).personTags, 'Guardian');
        Assert.areEqual(new List<String>{ 'Guardian', 'Mentor' }, YouthSummaryController.getSummary(parentWhoMentors.Id).personTags, 'Both');
        Assert.areEqual(new List<String>{ 'Mentor' }, YouthSummaryController.getSummary(mentor.Id).personTags, 'Mentor without household');
    }

    @isTest
    static void pendingCheckIsNotTaggedMentor() { // option B: Mentor only when Cleared
        Account household = TestDataFactory.createHousehold('Testfamily');
        Account parent = TestDataFactory.createPerson('Dario', 'Testguardian', '555-0112');
        Account volunteer = TestDataFactory.createPerson('Gina', 'Testmentor', '555-0200');
        TestDataFactory.addMember(household, parent, 'Guardian');
        setCheck(parent, 'Pending');
        setCheck(volunteer, 'Pending');

        Assert.areEqual(new List<String>{ 'Guardian' }, YouthSummaryController.getSummary(parent.Id).personTags, 'Pending check: no Mentor tag');
        Assert.isTrue(YouthSummaryController.getSummary(volunteer.Id).personTags.isEmpty(), 'Pending check and no household: no tag');
    }

    @isTest
    static void personWithNoRoleAndNoCheckHasNoTag() {
        Account stranger = TestDataFactory.createPerson('Eli', 'Testperson', '555-0300');
        Assert.isTrue(YouthSummaryController.getSummary(stranger.Id).personTags.isEmpty(), 'No tag');
    }

    // ---------- Programs ----------

    @isTest
    static void youthInBothPrograms() { // test 5
        Account kid = youth('Ana');
        TestDataFactory.enroll(kid, MENTORING, IN_PROGRESS, Date.newInstance(2025, 9, 15), Date.newInstance(2025, 9, 15));
        TestDataFactory.enroll(kid, STUDY_HALL, IN_PROGRESS, Date.newInstance(2026, 9, 12), Date.newInstance(2026, 9, 12));

        YouthSummary summary = YouthSummaryController.getSummary(kid.Id);

        Assert.isTrue(summary.isEnrolled, 'Enrolled');
        Assert.areEqual(2, summary.enrollments.size(), 'Two enrollments');
        Assert.areEqual(STUDY_HALL, summary.enrollments[0].programName, 'Newest start date first');
        Assert.areEqual(IN_PROGRESS, summary.enrollments[0].status, 'Status');
        Assert.areEqual(Date.newInstance(2026, 9, 12), summary.enrollments[0].startDate, 'Study Hall start date');
        Assert.areEqual(MENTORING, summary.enrollments[1].programName, 'Second program');
        Assert.areEqual(Date.newInstance(2025, 9, 15), summary.enrollments[1].startDate, 'One-to-One start date');
        Assert.isTrue(summary.enrollments[1].isCurrent, 'In Progress is current');
    }

    @isTest
    static void waitlistedYouthShowsWaitingDays() { // test 6
        Account kid = youth('Ana');
        // StartDate set to today on purpose: Salesforce fills it on insert, and the summary must ignore it.
        TestDataFactory.enroll(kid, MENTORING, 'Waitlisted', Date.today(), Date.today().addDays(-65));

        YouthSummary.Enrollment item = YouthSummaryController.getSummary(kid.Id).enrollments[0];

        Assert.isTrue(item.isWaitlisted, 'Waitlisted');
        Assert.areEqual(Date.today().addDays(-65), item.waitingSince, 'Waiting since the application date');
        Assert.areEqual(65, item.waitingDays, 'Waiting days = today minus ApplicationDate');
        Assert.isNull(item.startDate, 'StartDate is never shown for a waitlisted youth');
        Assert.isFalse(item.isCurrent, 'Waitlisted is not current');
    }

    @isTest
    static void completedEnrollmentIsNotCurrent() { // test 7
        Account kid = youth('Ruby');
        TestDataFactory.enroll(kid, MENTORING, 'Completed', Date.newInstance(2025, 9, 15), Date.newInstance(2025, 9, 15));

        YouthSummary summary = YouthSummaryController.getSummary(kid.Id);

        Assert.isTrue(summary.isEnrolled, 'A completed enrollment still shows the panels');
        Assert.areEqual('Completed', summary.enrollments[0].status, 'Shown with its status');
        Assert.isFalse(summary.enrollments[0].isCurrent, 'Not current');
        Assert.isFalse(summary.mentor.hasActiveMentor, 'No active mentor');
        Assert.isTrue(summary.mentor.isEnrolled, 'Still in One-to-One (Completed): "No active mentor", not "not enrolled"');
        Assert.isFalse(summary.studyHall.isEnrolled, 'Not enrolled in Study Hall');
    }

    @isTest
    static void personWithNoEnrollmentHidesPanels() { // test 8
        Account mentor = TestDataFactory.createPerson('Gina', 'Testmentor', '555-0200');

        YouthSummary summary = YouthSummaryController.getSummary(mentor.Id);

        Assert.isFalse(summary.isEnrolled, '"Not enrolled in a program" state');
        Assert.isTrue(summary.enrollments.isEmpty(), 'No enrollment');
        Assert.isNull(summary.household, 'Household panel hidden');
        Assert.isNull(summary.mentor, 'Mentor panel hidden');
        Assert.isNull(summary.studyHall, 'Study Hall panel hidden');
    }

    // ---------- Mentor and meetings ----------

    @isTest
    static void activeMatchShowsMentor() { // test 9
        Account kid = youth('Ana');
        Account mentor = TestDataFactory.createPerson('Gina', 'Testmentor', '555-0200');
        enrollInMentoring(kid);
        TestDataFactory.relate(mentor, kid, TestDataFactory.MENTOR_MENTEE, true, Date.newInstance(2025, 10, 1));

        YouthSummary.MentorPanel panel = YouthSummaryController.getSummary(kid.Id).mentor;

        Assert.isTrue(panel.hasActiveMentor, 'Active mentor');
        Assert.areEqual(mentor.Name, panel.mentorName, 'Mentor name');
        Assert.areEqual(Date.newInstance(2025, 10, 1), panel.matchStartDate, 'Match start date');
    }

    @isTest
    static void endedMatchIsNotShownAsCurrent() { // test 10
        Account kid = youth('Ana');
        Account oldMentor = TestDataFactory.createPerson('Gina', 'Testmentor', '555-0200');
        enrollInMentoring(kid);
        TestDataFactory.relate(oldMentor, kid, TestDataFactory.MENTOR_MENTEE, false, Date.newInstance(2025, 1, 1));

        YouthSummary.MentorPanel panel = YouthSummaryController.getSummary(kid.Id).mentor;

        Assert.isFalse(panel.hasActiveMentor, '"No active mentor" state');
        Assert.isNull(panel.mentorName, 'The old mentor is not shown');
        Assert.isFalse(panel.showMeetingWarning, 'No warning without an active mentor');
    }

    @isTest
    static void inverseAndFamilyRelationsAreNeverAMentor() { // test 11
        Account kid = youth('Ana');
        Account mentee = youth('Eli');
        Account mother = TestDataFactory.createPerson('Carla', 'Testguardian', '555-0111');
        enrollInMentoring(kid);
        // Active records on the same object that are not "someone mentors this youth":
        TestDataFactory.relate(mother, kid, TestDataFactory.PARENT_CHILD, true, null);      // family link
        TestDataFactory.relate(mentee, kid, TestDataFactory.MENTEE_MENTOR, true, null);     // inverse role pointing at the youth
        TestDataFactory.relate(kid, mentee, TestDataFactory.MENTOR_MENTEE, true, null);     // the youth is the mentor, not the mentee

        YouthSummary.MentorPanel panel = YouthSummaryController.getSummary(kid.Id).mentor;

        Assert.isFalse(panel.hasActiveMentor, 'Only a forward Mentor-Mentee record pointing at the youth is a mentor');
        Assert.isNull(panel.mentorName, 'No mentor name');
    }

    @isTest
    static void inverseRecordDoesNotDuplicateTheMentor() { // test 11, with a real match
        Account kid = youth('Ana');
        Account mentor = TestDataFactory.createPerson('Gina', 'Testmentor', '555-0200');
        enrollInMentoring(kid);
        TestDataFactory.relate(mentor, kid, TestDataFactory.MENTOR_MENTEE, true, Date.newInstance(2025, 10, 1));
        TestDataFactory.relate(kid, mentor, TestDataFactory.MENTEE_MENTOR, true, Date.newInstance(2025, 10, 1));

        YouthSummary.MentorPanel panel = YouthSummaryController.getSummary(kid.Id).mentor;

        Assert.areEqual(mentor.Name, panel.mentorName, 'The mentor comes from the forward record only');
    }

    @isTest
    static void meetingGapFlagAt22Days() { // test 12
        YouthSummary.MentorPanel panel = mentorPanelWithMeetingDaysAgo('Ana', 22);
        Assert.isTrue(panel.showMeetingWarning, '22 days sets the flag');
        Assert.areEqual('No meeting for 22 days (over 3 weeks)', panel.meetingWarning, 'Warning text');
        Assert.areEqual(22, panel.daysSinceLastMeeting, 'Days since last meeting');
    }

    @isTest
    static void noMeetingGapFlagAt21Or20Days() { // test 12
        Assert.isFalse(mentorPanelWithMeetingDaysAgo('Ana', 21).showMeetingWarning, '21 days does not set the flag');
        Assert.isFalse(mentorPanelWithMeetingDaysAgo('Bea', 20).showMeetingWarning, '20 days does not set the flag');
    }

    @isTest
    static void activeMentorWithoutMeetingSetsFlag() { // test 13
        Account kid = youth('Ana');
        Account mentor = TestDataFactory.createPerson('Gina', 'Testmentor', '555-0200');
        enrollInMentoring(kid);
        TestDataFactory.relate(mentor, kid, TestDataFactory.MENTOR_MENTEE, true, Date.today().addDays(-5));

        YouthSummary.MentorPanel panel = YouthSummaryController.getSummary(kid.Id).mentor;

        Assert.isFalse(panel.hasMeeting, 'No meeting');
        Assert.isTrue(panel.showMeetingWarning, 'Active mentor and no meeting sets the flag');
        Assert.isNotNull(panel.meetingWarning, 'A warning text is given');
    }

    @isTest
    static void onlyCompletedMeetingsCountAndThreeEarlierNewestFirst() { // test 14
        Account kid = youth('Ana');
        ProgramEnrollment pe = enrollInMentoring(kid);
        BenefitAssignment ba = TestDataFactory.assign(pe, YouthSummaryController.MEETING_BENEFIT);
        insert new List<BenefitDisbursement>{
            TestDataFactory.meeting(ba, Date.today().addDays(-1), 1, 'Absent'),    // newer, but not Completed
            TestDataFactory.meeting(ba, Date.today().addDays(-30), 1, 'Completed'),
            TestDataFactory.meeting(ba, Date.today().addDays(-2), 1.5, 'Completed'),
            TestDataFactory.meeting(ba, Date.today().addDays(-58), 1, 'Completed'),
            TestDataFactory.meeting(ba, Date.today().addDays(-16), 1, 'Completed'),
            TestDataFactory.meeting(ba, Date.today().addDays(-44), 1, 'Completed')
        };

        YouthSummary.MentorPanel panel = YouthSummaryController.getSummary(kid.Id).mentor;

        Assert.areEqual(Date.today().addDays(-2), panel.lastMeetingDate, 'The Absent meeting is ignored');
        Assert.isTrue(panel.lastMeetingHours == 1.5, 'Hours of the last meeting');
        Assert.areEqual(
            new List<Date>{ Date.today().addDays(-16), Date.today().addDays(-30), Date.today().addDays(-44) },
            panel.earlierMeetingDates,
            'At most 3 earlier meetings, newest first'
        );
    }

    // ---------- Study Hall ----------

    @isTest
    static void attendedTheMostRecentSession() { // test 15
        TestDataFactory.useCurrentTerm();
        Account kid = youth('Ana');
        BenefitAssignment ba = TestDataFactory.assign(enrollInStudyHall(kid), YouthSummaryController.SESSION_BENEFIT);
        BenefitSession older = TestDataFactory.createSession(Date.today().addDays(-14));
        BenefitSession latest = TestDataFactory.createSession(Date.today().addDays(-7));
        insert new List<BenefitDisbursement>{ TestDataFactory.attendance(ba, latest) };

        YouthSummary.StudyHallPanel panel = YouthSummaryController.getSummary(kid.Id).studyHall;

        Assert.isTrue(panel.isEnrolled, 'Enrolled in Study Hall');
        Assert.isFalse(YouthSummaryController.getSummary(kid.Id).mentor.isEnrolled, 'Study Hall only: not in One-to-One');
        Assert.areEqual(Date.today().addDays(-7), panel.lastSessionDate, 'Most recent started session');
        Assert.isTrue(panel.attendedLastSession, '"Attended"');
        Assert.areEqual(1, panel.attendedCount, 'x = 1');
        Assert.areEqual(2, panel.totalSessions, 'y = 2');
    }

    @isTest
    static void didNotAttendTheMostRecentSession() { // test 16
        TestDataFactory.useCurrentTerm();
        Account kid = youth('Ana');
        BenefitAssignment ba = TestDataFactory.assign(enrollInStudyHall(kid), YouthSummaryController.SESSION_BENEFIT);
        BenefitSession older = TestDataFactory.createSession(Date.today().addDays(-14));
        TestDataFactory.createSession(Date.today().addDays(-7));
        insert new List<BenefitDisbursement>{ TestDataFactory.attendance(ba, older) };

        YouthSummary.StudyHallPanel panel = YouthSummaryController.getSummary(kid.Id).studyHall;

        Assert.isFalse(panel.attendedLastSession, '"Not attended"');
        Assert.areEqual(1, panel.attendedCount, 'The older attendance still counts');
    }

    @isTest
    static void futureSessionIsNeverLastSaturday() { // test 17
        TestDataFactory.useCurrentTerm();
        Account kid = youth('Ana');
        BenefitAssignment ba = TestDataFactory.assign(enrollInStudyHall(kid), YouthSummaryController.SESSION_BENEFIT);
        BenefitSession past = TestDataFactory.createSession(Date.today().addDays(-7));
        TestDataFactory.createSession(Date.today().addDays(3));
        insert new List<BenefitDisbursement>{ TestDataFactory.attendance(ba, past) };

        YouthSummary.StudyHallPanel panel = YouthSummaryController.getSummary(kid.Id).studyHall;

        Assert.areEqual(Date.today().addDays(-7), panel.lastSessionDate, 'The future session is ignored');
        Assert.isTrue(panel.attendedLastSession, 'Attended the last started session');
        Assert.areEqual(1, panel.totalSessions, 'y counts started sessions only');
    }

    @isTest
    static void sessionsOutsideTheTermAreNotCounted() { // test 18
        TestDataFactory.useCurrentTerm(); // today - 60 to today + 60
        Account kid = youth('Ana');
        BenefitAssignment ba = TestDataFactory.assign(enrollInStudyHall(kid), YouthSummaryController.SESSION_BENEFIT);
        BenefitSession beforeTerm = TestDataFactory.createSession(Date.today().addDays(-80));
        BenefitSession inTerm = TestDataFactory.createSession(Date.today().addDays(-10));
        TestDataFactory.createSession(Date.today().addDays(-3));
        insert new List<BenefitDisbursement>{
            TestDataFactory.attendance(ba, beforeTerm),
            TestDataFactory.attendance(ba, inTerm)
        };

        YouthSummary.StudyHallPanel panel = YouthSummaryController.getSummary(kid.Id).studyHall;

        Assert.areEqual('Test term', panel.termName, 'Current term');
        Assert.areEqual(2, panel.totalSessions, 'y = started sessions in the term only');
        Assert.areEqual(1, panel.attendedCount, 'The attendance before the term is not counted');
        Assert.isFalse(panel.attendedLastSession, 'Missed the latest one');
    }

    @isTest
    static void walkInsNeverCountForAYouth() { // test 19
        TestDataFactory.useCurrentTerm();
        Account kid = youth('Ana');
        TestDataFactory.assign(enrollInStudyHall(kid), YouthSummaryController.SESSION_BENEFIT);
        BenefitAssignment walkIns = TestDataFactory.assign(TestDataFactory.enrollWalkIns(), YouthSummaryController.SESSION_BENEFIT);
        BenefitSession latest = TestDataFactory.createSession(Date.today().addDays(-7));
        insert new List<BenefitDisbursement>{ TestDataFactory.walkIns(walkIns, latest, 4) };

        YouthSummary.StudyHallPanel panel = YouthSummaryController.getSummary(kid.Id).studyHall;

        Assert.areEqual(0, panel.attendedCount, 'Walk-in counts are not the youth');
        Assert.isFalse(panel.attendedLastSession, 'Not attended');
        Assert.areEqual(1, panel.totalSessions, 'The session itself still counts in y');
    }

    @isTest
    static void noTermCoveringTodayFallsBackToLastPastTerm() { // test 20
        School_Term__mdt older = TestDataFactory.term('Older', Date.today().addDays(-300), Date.today().addDays(-200));
        School_Term__mdt recent = TestDataFactory.term('Recent', Date.today().addDays(-150), Date.today().addDays(-20));
        School_Term__mdt future = TestDataFactory.term('Future', Date.today().addDays(10), Date.today().addDays(100));
        YouthSummaryController.termsOverride = new List<School_Term__mdt>{ older, future, recent };
        Account kid = youth('Ana');
        BenefitAssignment ba = TestDataFactory.assign(enrollInStudyHall(kid), YouthSummaryController.SESSION_BENEFIT);
        BenefitSession inRecent = TestDataFactory.createSession(Date.today().addDays(-30));
        TestDataFactory.createSession(Date.today().addDays(-5)); // between terms: not counted
        insert new List<BenefitDisbursement>{ TestDataFactory.attendance(ba, inRecent) };

        YouthSummary.StudyHallPanel panel = YouthSummaryController.getSummary(kid.Id).studyHall;

        Assert.areEqual('Recent', panel.termName, 'Most recent past term');
        Assert.areEqual(1, panel.totalSessions, 'Only that term\'s sessions');
        Assert.isTrue(panel.attendedLastSession, 'Last session of that term attended');
    }

    @isTest
    static void noTermAtAllGivesZeroWithoutError() { // test 20, no past term either
        YouthSummaryController.termsOverride = new List<School_Term__mdt>{
            TestDataFactory.term('Future', Date.today().addDays(10), Date.today().addDays(100))
        };
        Account kid = youth('Ana');
        enrollInStudyHall(kid);

        YouthSummary.StudyHallPanel panel = YouthSummaryController.getSummary(kid.Id).studyHall;

        Assert.isTrue(panel.isEnrolled, 'Still enrolled');
        Assert.isNull(panel.termName, 'No term');
        Assert.areEqual(0, panel.totalSessions, 'y = 0');
    }

    @isTest
    static void lateEveningSessionKeepsItsLocalDate() { // decision E
        // Run as a US user: 23:30 on a Saturday in New York is already Sunday in GMT.
        // The running user is switched to New York (rolled back after the test): a new test user
        // would lack the Nonprofit Cloud licence needed to see Program.
        User newYorker = [SELECT Id FROM User WHERE Id = :UserInfo.getUserId()];
        newYorker.TimeZoneSidKey = 'America/New_York';
        update newYorker;

        System.runAs(newYorker) {
            TestDataFactory.useCurrentTerm();
            Account kid = youth('Ana');
            BenefitAssignment ba = TestDataFactory.assign(enrollInStudyHall(kid), YouthSummaryController.SESSION_BENEFIT);
            Date sessionDay = Date.today().addDays(-7);
            BenefitSession late = TestDataFactory.createSession(Datetime.newInstance(sessionDay, Time.newInstance(23, 30, 0, 0)));
            insert new List<BenefitDisbursement>{ TestDataFactory.attendance(ba, late) };

            YouthSummary.StudyHallPanel panel = YouthSummaryController.getSummary(kid.Id).studyHall;

            Assert.areEqual(sessionDay, panel.lastSessionDate, 'The local date is used, not the GMT date');
            Assert.areNotEqual(late.StartDateTime.dateGmt(), panel.lastSessionDate, 'The GMT date is the next day');
        }
    }

    @isTest
    static void pickTermPrefersTheTermContainingTheDay() {
        School_Term__mdt fall = TestDataFactory.term('Fall', Date.newInstance(2026, 9, 12), Date.newInstance(2026, 12, 19));
        School_Term__mdt spring = TestDataFactory.term('Spring', Date.newInstance(2027, 1, 9), Date.newInstance(2027, 6, 12));
        List<School_Term__mdt> terms = new List<School_Term__mdt>{ spring, fall };

        Assert.areEqual('Fall', YouthSummaryController.pickTerm(terms, Date.newInstance(2026, 12, 9)).MasterLabel, 'Inside Fall');
        Assert.areEqual('Fall', YouthSummaryController.pickTerm(terms, Date.newInstance(2026, 12, 19)).MasterLabel, 'Last day is inside');
        Assert.areEqual('Fall', YouthSummaryController.pickTerm(terms, Date.newInstance(2027, 1, 2)).MasterLabel, 'Winter break: last past term');
        Assert.areEqual('Spring', YouthSummaryController.pickTerm(terms, Date.newInstance(2027, 1, 9)).MasterLabel, 'First day of Spring');
        Assert.isNull(YouthSummaryController.pickTerm(terms, Date.newInstance(2026, 1, 1)), 'Before every term');
    }

    // ---------- Safety ----------

    @isTest
    static void summaryNeverContainsBirthdateOrReferralSource() { // test 21
        Account kid = youth('Ana');
        Date birthdate = Date.newInstance(2011, 4, 9);
        update new Account(Id = kid.Id, PersonBirthdate = birthdate, Referral_Source__pc = 'Juvenile court diversion');
        enrollInMentoring(kid);

        String serialized = JSON.serialize(YouthSummaryController.getSummary(kid.Id));

        Assert.isFalse(serialized.contains('2011-04-09'), 'No birthdate in the summary');
        Assert.isFalse(serialized.contains('Juvenile'), 'No referral source in the summary');
        Assert.isFalse(serialized.toLowerCase().contains('birth'), 'No birthdate field at all');
        Assert.isFalse(serialized.toLowerCase().contains('referral'), 'No referral field at all');
    }

    @isTest
    static void nullIdGivesCleanError() { // test 22
        try {
            YouthSummaryController.getSummary(null);
            Assert.fail('An AuraHandledException was expected');
        } catch (AuraHandledException e) {
            Assert.areEqual(YouthSummaryController.NOT_A_PERSON, e.getMessage(), 'Short user-safe message');
        }
    }

    @isTest
    static void idOfAnotherRecordGivesCleanError() { // test 22
        Id programId = [SELECT Id FROM Program LIMIT 1].Id;
        Account household = TestDataFactory.createHousehold('Testfamily');
        for (Id wrongId : new List<Id>{ programId, household.Id }) {
            try {
                YouthSummaryController.getSummary(wrongId);
                Assert.fail('An AuraHandledException was expected for ' + wrongId);
            } catch (AuraHandledException e) {
                Assert.areEqual(YouthSummaryController.NOT_A_PERSON, e.getMessage(), 'Short user-safe message, no stack trace');
            }
        }
    }
}

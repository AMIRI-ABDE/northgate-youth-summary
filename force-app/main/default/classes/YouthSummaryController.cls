/**
 * Read-only youth summary for a person account record page (component youthSummary).
 * All rules are computed here; the component only displays the result.
 * Privacy: never queries birthdate, referral source or meeting descriptions.
 */
public with sharing class YouthSummaryController {
    public static final Integer MEETING_GAP_DAYS = 21;
    public static final Integer EARLIER_MEETINGS_SHOWN = 3;

    @TestVisible static final String MENTORING_PROGRAM = 'One-to-One Mentoring';
    @TestVisible static final String STUDY_HALL_PROGRAM = 'Saturday Study Hall';
    @TestVisible static final String MEETING_BENEFIT = 'Mentoring Meeting';
    @TestVisible static final String SESSION_BENEFIT = 'Study Hall Session';
    /** Forward match record: ContactId = mentor, RelatedContactId = youth. The same object also holds family links. */
    @TestVisible static final String MENTOR_ROLE = 'Mentor-Mentee-CCR';
    @TestVisible static final String HOUSEHOLD_RECORD_TYPE = 'Household';
    @TestVisible static final String NOT_A_PERSON = 'The youth summary is only available on a person record.';
    @TestVisible static final String LOAD_ERROR = 'The youth summary could not be loaded. Refresh the page or contact your administrator.';

    static final List<String> OUR_PROGRAMS = new List<String>{ MENTORING_PROGRAM, STUDY_HALL_PROGRAM };
    static final String GUARDIAN_ROLE = 'Guardian';
    static final String YOUTH_ROLE = 'Youth';
    static final String MENTOR_TAG = 'Mentor';
    static final String CHECK_CLEARED = 'Cleared';
    static final String STATUS_IN_PROGRESS = 'In Progress';
    static final String STATUS_WAITLISTED = 'Waitlisted';
    static final String COMPLETED = 'Completed';
    static final String SESSION_CANCELLED = 'Cancelled';
    static final Integer MEETINGS_TO_READ = EARLIER_MEETINGS_SHOWN + 1;
    static final Time MIDNIGHT = Time.newInstance(0, 0, 0, 0);

    /** Set by tests only: terms used instead of the School_Term__mdt records (custom metadata cannot be inserted in a test). */
    @TestVisible static List<School_Term__mdt> termsOverride;

    /**
     * Builds the summary for one person.
     * @param accountId the person account Id (the record page's recordId)
     * @return the summary; panels other than enrollments are null when the person is not enrolled
     * @throws AuraHandledException with a short user-safe message on bad input or any unexpected error
     */
    @AuraEnabled(cacheable=true)
    public static YouthSummary getSummary(Id accountId) {
        try {
            return buildSummary(accountId);
        } catch (AuraHandledException e) {
            throw e;
        } catch (Exception e) {
            System.debug(LoggingLevel.ERROR, 'Youth summary failed for ' + accountId + ': ' + e.getMessage() + ' ' + e.getStackTraceString());
            throw auraError(LOAD_ERROR);
        }
    }

    private static YouthSummary buildSummary(Id accountId) {
        if (accountId == null) {
            throw auraError(NOT_A_PERSON);
        }
        List<Account> people = [
            SELECT Id, Name, PersonContactId FROM Account
            WHERE Id = :accountId AND IsPersonAccount = true
            WITH USER_MODE
        ];
        if (people.isEmpty()) {
            throw auraError(NOT_A_PERSON);
        }
        Id contactId = people[0].PersonContactId;

        YouthSummary summary = new YouthSummary();
        summary.personName = people[0].Name;
        // Household memberships: used for the person's tags and for the Household panel.
        List<AccountContactRelation> memberships = [
            SELECT AccountId, Account.Name, Roles FROM AccountContactRelation
            WHERE ContactId = :contactId AND IsActive = true
            AND Account.RecordType.DeveloperName = :HOUSEHOLD_RECORD_TYPE
            WITH USER_MODE
            ORDER BY Account.Name
        ];
        summary.personTags = personTags(memberships, isClearedMentor(accountId));

        List<ProgramEnrollment> enrollments = [
            SELECT Id, Program.Name, Status, StartDate, ApplicationDate FROM ProgramEnrollment
            WHERE ContactId = :contactId AND Program.Name IN :OUR_PROGRAMS
            WITH USER_MODE
            ORDER BY StartDate DESC NULLS LAST
        ];
        summary.isEnrolled = !enrollments.isEmpty();
        if (!summary.isEnrolled) {
            return summary; // "Not enrolled in a program": the other panels stay hidden
        }
        for (ProgramEnrollment pe : enrollments) {
            summary.enrollments.add(toEnrollment(pe));
        }
        summary.household = buildHousehold(contactId, memberships);
        summary.mentor = buildMentor(contactId, enrollmentIds(enrollments, MENTORING_PROGRAM));
        summary.studyHall = buildStudyHall(enrollmentIds(enrollments, STUDY_HALL_PROGRAM));
        return summary;
    }

    private static YouthSummary.Enrollment toEnrollment(ProgramEnrollment pe) {
        YouthSummary.Enrollment item = new YouthSummary.Enrollment();
        item.enrollmentId = pe.Id;
        item.programName = pe.Program.Name;
        item.status = pe.Status;
        item.isCurrent = pe.Status == STATUS_IN_PROGRESS;
        item.isWaitlisted = pe.Status == STATUS_WAITLISTED;
        if (item.isWaitlisted) {
            // Waiting since = ApplicationDate. StartDate is ignored: Salesforce fills it with the creation date.
            item.waitingSince = pe.ApplicationDate;
            if (pe.ApplicationDate != null) {
                item.waitingDays = pe.ApplicationDate.daysBetween(Date.today());
            }
        } else {
            item.startDate = pe.StartDate;
        }
        return item;
    }

    private static Set<Id> enrollmentIds(List<ProgramEnrollment> enrollments, String programName) {
        Set<Id> ids = new Set<Id>();
        for (ProgramEnrollment pe : enrollments) {
            if (pe.Program.Name == programName) {
                ids.add(pe.Id);
            }
        }
        return ids;
    }

    /**
     * Tags for the person whose page is open: Youth and Guardian from their household role(s),
     * Mentor only when their background check is Cleared (assumption "option B": the tag means allowed to mentor).
     */
    private static List<String> personTags(List<AccountContactRelation> memberships, Boolean clearedMentor) {
        Set<String> roles = new Set<String>();
        for (AccountContactRelation membership : memberships) {
            if (membership.Roles != null) {
                roles.addAll(membership.Roles.split(';'));
            }
        }
        List<String> tags = new List<String>();
        for (String role : new List<String>{ YOUTH_ROLE, GUARDIAN_ROLE }) {
            if (roles.contains(role)) {
                tags.add(role);
            }
        }
        if (clearedMentor) {
            tags.add(MENTOR_TAG);
        }
        return tags;
    }

    /** True when the person's background check is Cleared. False when the running user cannot read the field. */
    private static Boolean isClearedMentor(Id accountId) {
        if (!Schema.SObjectType.Contact.fields.Background_Check_Status__c.isAccessible()) {
            return false;
        }
        Account person = [SELECT Background_Check_Status__pc FROM Account WHERE Id = :accountId WITH USER_MODE];
        return person.Background_Check_Status__pc == CHECK_CLEARED;
    }

    private static YouthSummary.HouseholdPanel buildHousehold(Id contactId, List<AccountContactRelation> memberships) {
        YouthSummary.HouseholdPanel panel = new YouthSummary.HouseholdPanel();
        if (memberships.isEmpty()) {
            return panel; // "No household on file"
        }
        panel.hasHousehold = true;
        panel.householdName = memberships[0].Account.Name;
        for (AccountContactRelation member : [
            SELECT ContactId, Contact.Name, Contact.Phone, Roles FROM AccountContactRelation
            WHERE AccountId = :memberships[0].AccountId AND IsActive = true AND ContactId != :contactId
            WITH USER_MODE
            ORDER BY Contact.Name
        ]) {
            if (isGuardian(member.Roles)) {
                panel.guardians.add(new YouthSummary.Guardian(member.Contact.Name, member.Contact.Phone));
            } else {
                panel.otherMembers.add(new YouthSummary.Member(member.Contact.Name, roleLabel(member.Roles)));
            }
        }
        panel.hasGuardian = !panel.guardians.isEmpty();
        return panel;
    }

    private static Boolean isGuardian(String roles) {
        return roles != null && roles.split(';').contains(GUARDIAN_ROLE);
    }

    /** Multi-select picklist "Youth;Other" -> "Youth, Other" for display. */
    private static String roleLabel(String roles) {
        return roles == null ? null : roles.replace(';', ', ');
    }

    private static YouthSummary.MentorPanel buildMentor(Id youthContactId, Set<Id> mentoringEnrollmentIds) {
        YouthSummary.MentorPanel panel = new YouthSummary.MentorPanel();
        panel.isEnrolled = !mentoringEnrollmentIds.isEmpty();
        List<ContactContactRelation> matches = [
            SELECT Contact.Name, StartDate FROM ContactContactRelation
            WHERE RelatedContactId = :youthContactId AND IsActive = true
            AND PartyRoleRelation.Name = :MENTOR_ROLE
            WITH USER_MODE
            ORDER BY StartDate DESC NULLS LAST
            LIMIT 1
        ];
        if (!matches.isEmpty()) {
            panel.hasActiveMentor = true;
            panel.mentorName = matches[0].Contact.Name;
            panel.matchStartDate = matches[0].StartDate;
        }

        // Meeting date = ActualCompletionDate (required on every disbursement), in the user's time zone.
        List<BenefitDisbursement> meetings = [
            SELECT ActualCompletionDate, DisbursedQuantity FROM BenefitDisbursement
            WHERE ProgramEnrollmentId IN :mentoringEnrollmentIds AND DisbursementStatus = :COMPLETED
            AND BenefitAssignment.Benefit.Name = :MEETING_BENEFIT
            WITH USER_MODE
            ORDER BY ActualCompletionDate DESC
            LIMIT :MEETINGS_TO_READ
        ];
        if (!meetings.isEmpty()) {
            panel.hasMeeting = true;
            panel.lastMeetingDate = meetings[0].ActualCompletionDate.date();
            panel.lastMeetingHours = meetings[0].DisbursedQuantity;
            panel.daysSinceLastMeeting = panel.lastMeetingDate.daysBetween(Date.today());
            for (Integer i = 1; i < meetings.size(); i++) {
                panel.earlierMeetingDates.add(meetings[i].ActualCompletionDate.date());
            }
        }

        if (panel.hasActiveMentor && !panel.hasMeeting) {
            panel.showMeetingWarning = true;
            panel.meetingWarning = 'No meeting recorded since the match started';
        } else if (panel.hasActiveMentor && panel.daysSinceLastMeeting > MEETING_GAP_DAYS) {
            panel.showMeetingWarning = true;
            panel.meetingWarning = 'No meeting for ' + panel.daysSinceLastMeeting + ' days (over 3 weeks)';
        }
        return panel;
    }

    private static YouthSummary.StudyHallPanel buildStudyHall(Set<Id> studyHallEnrollmentIds) {
        YouthSummary.StudyHallPanel panel = new YouthSummary.StudyHallPanel();
        panel.isEnrolled = !studyHallEnrollmentIds.isEmpty();
        if (!panel.isEnrolled) {
            return panel; // "Not enrolled in Study Hall"
        }
        School_Term__mdt term = pickTerm(loadTerms(), Date.today());
        if (term == null) {
            return panel; // no term configured: 0 of 0
        }
        panel.termName = term.MasterLabel;

        // Term bounds as local datetimes: from the first day 00:00 to the day after the last day 00:00.
        Datetime termStart = Datetime.newInstance(term.Start_Date__c, MIDNIGHT);
        Datetime termEnd = Datetime.newInstance(term.End_Date__c.addDays(1), MIDNIGHT);
        Datetime now = System.now();
        // Started sessions only (StartDateTime <= now), newest first. A future session is never "last Saturday".
        List<BenefitSession> sessions = [
            SELECT Id, StartDateTime FROM BenefitSession
            WHERE BenefitSchedule.Benefit.Name = :SESSION_BENEFIT
            AND BenefitSchedule.Benefit.Program.Name = :STUDY_HALL_PROGRAM
            AND StartDateTime >= :termStart AND StartDateTime < :termEnd AND StartDateTime <= :now
            AND Status != :SESSION_CANCELLED
            WITH USER_MODE
            ORDER BY StartDateTime DESC
        ];
        panel.totalSessions = sessions.size();
        if (sessions.isEmpty()) {
            return panel;
        }
        panel.hasStartedSession = true;
        panel.lastSessionDate = sessions[0].StartDateTime.date(); // .date() = user's time zone, never dateGMT()

        Set<Id> sessionIds = new Map<Id, BenefitSession>(sessions).keySet();
        Set<Id> attendedSessionIds = new Set<Id>();
        // Only the youth's own enrollments: walk-in counts sit on the anonymous enrollment and never count here.
        for (BenefitDisbursement d : [
            SELECT BenefitSessionId FROM BenefitDisbursement
            WHERE ProgramEnrollmentId IN :studyHallEnrollmentIds AND BenefitSessionId IN :sessionIds
            AND DisbursementStatus = :COMPLETED
            WITH USER_MODE
        ]) {
            attendedSessionIds.add(d.BenefitSessionId);
        }
        panel.attendedCount = attendedSessionIds.size();
        panel.attendedLastSession = attendedSessionIds.contains(sessions[0].Id);
        return panel;
    }

    private static List<School_Term__mdt> loadTerms() {
        if (termsOverride != null) {
            return termsOverride;
        }
        return [SELECT MasterLabel, Start_Date__c, End_Date__c FROM School_Term__mdt WITH USER_MODE];
    }

    /**
     * Picks "this term": the term whose dates contain the given day; if none, the most recent past term.
     * @param terms the available terms
     * @param day usually today
     * @return the term, or null when no term contains the day and none has ended
     */
    @TestVisible
    private static School_Term__mdt pickTerm(List<School_Term__mdt> terms, Date day) {
        School_Term__mdt latestPast;
        for (School_Term__mdt term : terms) {
            if (term.Start_Date__c <= day && day <= term.End_Date__c) {
                return term;
            }
            if (term.End_Date__c < day && (latestPast == null || term.End_Date__c > latestPast.End_Date__c)) {
                latestPast = term;
            }
        }
        return latestPast;
    }

    private static AuraHandledException auraError(String message) {
        AuraHandledException e = new AuraHandledException(message);
        e.setMessage(message); // so getMessage() returns the text, not "Script-thrown exception"
        return e;
    }
}

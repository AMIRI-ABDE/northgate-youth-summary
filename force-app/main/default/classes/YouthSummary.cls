/**
 * Data returned to the youthSummary component: one inner class per panel.
 * Plain data only (like a Java DTO). Every value is computed by YouthSummaryController.
 * Never add birthdate, referral source or meeting descriptions here.
 */
public with sharing class YouthSummary {
    @AuraEnabled public String personName;
    /** Tags for the person whose page is open, in this order: Youth, Guardian, Mentor (only when the check is Cleared). */
    @AuraEnabled public List<String> personTags = new List<String>();
    /** False when the person has no enrollment in our two programs: the component then hides the other panels. */
    @AuraEnabled public Boolean isEnrolled = false;
    @AuraEnabled public List<Enrollment> enrollments = new List<Enrollment>();
    @AuraEnabled public HouseholdPanel household;
    @AuraEnabled public MentorPanel mentor;
    @AuraEnabled public StudyHallPanel studyHall;

    public class Enrollment {
        @AuraEnabled public Id enrollmentId;
        @AuraEnabled public String programName;
        @AuraEnabled public String status;
        /** Null for a waitlisted enrollment: its StartDate is not meaningful (Salesforce fills it on insert). */
        @AuraEnabled public Date startDate;
        /** True only for In Progress. */
        @AuraEnabled public Boolean isCurrent = false;
        @AuraEnabled public Boolean isWaitlisted = false;
        @AuraEnabled public Date waitingSince;
        @AuraEnabled public Integer waitingDays;
    }

    public class HouseholdPanel {
        @AuraEnabled public Boolean hasHousehold = false;
        @AuraEnabled public String householdName;
        @AuraEnabled public Boolean hasGuardian = false;
        @AuraEnabled public List<Guardian> guardians = new List<Guardian>();
        /** The other members who are not guardians (siblings, for example), with their household role. */
        @AuraEnabled public List<Member> otherMembers = new List<Member>();
    }

    public class Member {
        @AuraEnabled public String name;
        /** Household role(s) as shown to staff, e.g. "Youth". Null when no role is set. */
        @AuraEnabled public String role;

        public Member(String name, String role) {
            this.name = name;
            this.role = role;
        }
    }

    public class Guardian {
        @AuraEnabled public String name;
        @AuraEnabled public String phone;

        public Guardian(String name, String phone) {
            this.name = name;
            this.phone = phone;
        }
    }

    public class MentorPanel {
        /** False when the youth has no One-to-One Mentoring enrollment: the panel then says "Not enrolled in One-to-One Mentoring". */
        @AuraEnabled public Boolean isEnrolled = false;
        @AuraEnabled public Boolean hasActiveMentor = false;
        @AuraEnabled public String mentorName;
        @AuraEnabled public Date matchStartDate;
        @AuraEnabled public Boolean hasMeeting = false;
        @AuraEnabled public Date lastMeetingDate;
        @AuraEnabled public Decimal lastMeetingHours;
        @AuraEnabled public Integer daysSinceLastMeeting;
        /** Up to 3 meeting dates before the last one, newest first. */
        @AuraEnabled public List<Date> earlierMeetingDates = new List<Date>();
        @AuraEnabled public Boolean showMeetingWarning = false;
        @AuraEnabled public String meetingWarning;
    }

    public class StudyHallPanel {
        @AuraEnabled public Boolean isEnrolled = false;
        @AuraEnabled public String termName;
        /** False when no session of the term has started yet. */
        @AuraEnabled public Boolean hasStartedSession = false;
        @AuraEnabled public Date lastSessionDate;
        @AuraEnabled public Boolean attendedLastSession = false;
        @AuraEnabled public Integer attendedCount = 0;
        @AuraEnabled public Integer totalSessions = 0;
    }
}

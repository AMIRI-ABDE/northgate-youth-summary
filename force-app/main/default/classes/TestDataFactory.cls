/**
 * Builds the records the youth summary tests need. Test data only: nothing here touches real data,
 * because tests run with SeeAllData=false and every insert is rolled back after each test.
 * Names are fictional.
 */
@isTest
public class TestDataFactory {
    public static final String MENTOR_MENTEE = 'Mentor-Mentee-CCR';
    public static final String MENTEE_MENTOR = 'Mentee-Mentor-CCR';
    public static final String PARENT_CHILD = 'Parent-Child-CCR';
    static final Time EVENING = Time.newInstance(18, 0, 0, 0);

    /** Programs, benefits, the Study Hall schedule and the relationship roles. Call once from @testSetup. */
    public static void createReferenceData() {
        // Units first: a benefit type and a benefit both need one ("Select a unit of measure").
        UnitOfMeasure hour = new UnitOfMeasure(Name = 'Test Hour', UnitCode = 'TestHour', Type = 'Not Applicable');
        UnitOfMeasure sessionUnit = new UnitOfMeasure(Name = 'Test Session', UnitCode = 'TestSession', Type = 'Not Applicable');
        insert new List<UnitOfMeasure>{ hour, sessionUnit };

        BenefitType mentoringType = new BenefitType(Name = 'Test Mentoring', ProcessType = 'ProgramManagement', UnitofMeasureId = hour.Id);
        BenefitType academicType = new BenefitType(Name = 'Test Academic Support', ProcessType = 'ProgramManagement', UnitofMeasureId = sessionUnit.Id);
        insert new List<BenefitType>{ mentoringType, academicType };

        Program mentoring = new Program(Name = YouthSummaryController.MENTORING_PROGRAM, Status = 'Active');
        Program studyHall = new Program(Name = YouthSummaryController.STUDY_HALL_PROGRAM, Status = 'Active');
        insert new List<Program>{ mentoring, studyHall };

        Benefit meeting = new Benefit(
            Name = YouthSummaryController.MEETING_BENEFIT, BenefitTypeId = mentoringType.Id, ProgramId = mentoring.Id, UnitId = hour.Id,
            IsActive = true, BenefitStatus = 'Active'
        );
        Benefit session = new Benefit(
            Name = YouthSummaryController.SESSION_BENEFIT, BenefitTypeId = academicType.Id, ProgramId = studyHall.Id, UnitId = sessionUnit.Id,
            IsActive = true, BenefitStatus = 'Active'
        );
        insert new List<Benefit>{ meeting, session };

        Datetime firstStart = Datetime.newInstance(Date.today().addDays(-90), Time.newInstance(9, 0, 0, 0));
        insert new BenefitSchedule(
            Name = 'Test Study Hall schedule',
            BenefitId = session.Id,
            FirstSessionStartDateTime = firstStart,
            FirstSessionEndDateTime = firstStart.addHours(3),
            DefaultBenefitQuantity = 1
        );

        insert new List<PartyRoleRelation>{
            role(MENTOR_MENTEE, 'Mentor', 'Mentee'),
            role(MENTEE_MENTOR, 'Mentee', 'Mentor'),
            role(PARENT_CHILD, 'Parent', 'Child')
        };
    }

    private static PartyRoleRelation role(String name, String roleName, String relatedRoleName) {
        return new PartyRoleRelation(
            Name = name,
            RoleName = roleName,
            RelatedRoleName = relatedRoleName,
            RelationshipObjectName = 'Contact_Contact_Relationship'
        );
    }

    /** A person account; the returned record has PersonContactId filled. */
    public static Account createPerson(String firstName, String lastName, String phone) {
        Account person = new Account(
            RecordTypeId = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName().get('PersonAccount').getRecordTypeId(),
            FirstName = firstName,
            LastName = lastName,
            Phone = phone
        );
        // Test people share last names and phones on purpose: duplicate alerts must not block the insert.
        Database.DMLOptions options = new Database.DMLOptions();
        options.DuplicateRuleHeader.allowSave = true;
        options.OptAllOrNone = true;
        Database.insert(person, options);
        return [SELECT Id, Name, PersonContactId FROM Account WHERE Id = :person.Id];
    }

    public static Account createHousehold(String name) {
        Account household = new Account(
            RecordTypeId = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName()
                .get(YouthSummaryController.HOUSEHOLD_RECORD_TYPE).getRecordTypeId(),
            Name = name
        );
        insert household;
        return household;
    }

    /** Household membership with a role (Guardian or Youth). */
    public static void addMember(Account household, Account person, String role) {
        insert new AccountContactRelation(
            AccountId = household.Id,
            ContactId = person.PersonContactId,
            Roles = role,
            IsActive = true
        );
    }

    /** Enrollment as the UI creates it: participant in ContactId, AccountId empty. */
    public static ProgramEnrollment enroll(Account person, String programName, String status, Date startDate, Date applicationDate) {
        ProgramEnrollment pe = new ProgramEnrollment(
            Name = person.Name + '-' + programName,
            ProgramId = [SELECT Id FROM Program WHERE Name = :programName LIMIT 1].Id,
            ContactId = person.PersonContactId,
            Status = status,
            StartDate = startDate,
            ApplicationDate = applicationDate,
            IsActive = true,
            IsAnonymous = false
        );
        insert pe;
        return pe;
    }

    /** The anonymous walk-ins enrollment of Study Hall. */
    public static ProgramEnrollment enrollWalkIns() {
        ProgramEnrollment pe = new ProgramEnrollment(
            Name = 'Study Hall walk-ins',
            ProgramId = [SELECT Id FROM Program WHERE Name = :YouthSummaryController.STUDY_HALL_PROGRAM LIMIT 1].Id,
            Status = 'In Progress',
            IsActive = true,
            IsAnonymous = true
        );
        insert pe;
        return pe;
    }

    /** A ContactContactRelation from one person to another with the given role (by PartyRoleRelation name). */
    public static ContactContactRelation relate(Account fromPerson, Account toPerson, String roleName, Boolean isActive, Date startDate) {
        ContactContactRelation ccr = new ContactContactRelation(
            ContactId = fromPerson.PersonContactId,
            RelatedContactId = toPerson.PersonContactId,
            PartyRoleRelationId = [SELECT Id FROM PartyRoleRelation WHERE Name = :roleName LIMIT 1].Id,
            IsActive = isActive,
            StartDate = startDate
        );
        insert ccr;
        return ccr;
    }

    /** Links an enrollment to a benefit (required parent of every disbursement). */
    public static BenefitAssignment assign(ProgramEnrollment pe, String benefitName) {
        BenefitAssignment ba = new BenefitAssignment(
            BenefitId = [SELECT Id FROM Benefit WHERE Name = :benefitName LIMIT 1].Id,
            ParentRecordId = pe.Id,
            ProgramEnrollmentId = pe.Id,
            EnrolleeId = pe.ContactId,
            Status = 'Active'
        );
        insert ba;
        return ba;
    }

    /** A mentoring meeting that ended on the given day at 18:00 (user's time zone). Not inserted. */
    public static BenefitDisbursement meeting(BenefitAssignment ba, Date day, Decimal hours, String status) {
        Datetime endsAt = Datetime.newInstance(day, EVENING);
        return new BenefitDisbursement(
            BenefitAssignmentId = ba.Id,
            ProgramEnrollmentId = ba.ProgramEnrollmentId,
            RecipientType = 'Program Enrollment',
            DisbursementStatus = status,
            DisbursedQuantity = hours,
            StartDate = endsAt.addMinutes(-(Integer) (hours * 60)),
            ActualCompletionDate = endsAt,
            Description = 'Mentoring meeting'
        );
    }

    /** A Study Hall session starting at the given local date and time, 3 hours long. */
    public static BenefitSession createSession(Datetime startsAt) {
        BenefitSession s = new BenefitSession(
            Name = 'Test session ' + startsAt.format('yyyy-MM-dd HH:mm'),
            BenefitScheduleId = [SELECT Id FROM BenefitSchedule LIMIT 1].Id,
            StartDateTime = startsAt,
            EndDateTime = startsAt.addHours(3),
            Status = 'Scheduled'
        );
        insert s;
        return s;
    }

    /** Session on a day at 9:00 local time. */
    public static BenefitSession createSession(Date day) {
        return createSession(Datetime.newInstance(day, Time.newInstance(9, 0, 0, 0)));
    }

    /** One youth's attendance on a session. Not inserted. */
    public static BenefitDisbursement attendance(BenefitAssignment ba, BenefitSession s) {
        return new BenefitDisbursement(
            BenefitAssignmentId = ba.Id,
            ProgramEnrollmentId = ba.ProgramEnrollmentId,
            BenefitSessionId = s.Id,
            RecipientType = 'Program Enrollment',
            DisbursementStatus = 'Completed',
            DisbursedQuantity = 1,
            StartDate = s.StartDateTime,
            ActualCompletionDate = s.EndDateTime
        );
    }

    /** Walk-in count on a session, on the anonymous enrollment. Not inserted. */
    public static BenefitDisbursement walkIns(BenefitAssignment ba, BenefitSession s, Integer count) {
        BenefitDisbursement d = attendance(ba, s);
        d.RecipientType = 'Walk-in';
        d.RecipientCount = count;
        return d;
    }

    /** An in-memory School_Term__mdt (custom metadata cannot be inserted in a test). */
    public static School_Term__mdt term(String label, Date startDate, Date endDate) {
        return (School_Term__mdt) JSON.deserialize(
            JSON.serialize(new Map<String, Object>{
                'MasterLabel' => label,
                'Start_Date__c' => startDate,
                'End_Date__c' => endDate
            }),
            School_Term__mdt.class
        );
    }

    /** A term from 60 days ago to 60 days ahead, so "this term" always contains today. */
    public static void useCurrentTerm() {
        YouthSummaryController.termsOverride = new List<School_Term__mdt>{
            term('Test term', Date.today().addDays(-60), Date.today().addDays(60))
        };
    }
}

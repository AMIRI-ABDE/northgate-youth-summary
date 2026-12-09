import { createElement } from '@lwc/engine-dom';
import YouthSummary from 'c/youthSummary';
import getSummary from '@salesforce/apex/YouthSummaryController.getSummary';

// Replace the Apex wire with a test adapter we can feed with emit() / error().
jest.mock(
    '@salesforce/apex/YouthSummaryController.getSummary',
    () => {
        const { createApexTestWireAdapter } = require('@salesforce/sfdx-lwc-jest');
        return { default: createApexTestWireAdapter(jest.fn()) };
    },
    { virtual: true }
);

// Fictional data, shaped like YouthSummaryController.getSummary's JSON.
const ENROLLED = {
    personName: 'Ana Test',
    personTags: ['Youth'],
    isEnrolled: true,
    enrollments: [
        { enrollmentId: 'e1', programName: 'Saturday Study Hall', status: 'In Progress', startDate: '2026-09-12', isCurrent: true, isWaitlisted: false },
        { enrollmentId: 'e2', programName: 'One-to-One Mentoring', status: 'Waitlisted', startDate: null, isCurrent: false, isWaitlisted: true, waitingSince: '2026-10-05', waitingDays: 65 }
    ],
    household: {
        hasHousehold: true,
        householdName: 'Test (Oak St)',
        hasGuardian: true,
        guardians: [{ name: 'Carla Test', phone: '555-0111' }],
        otherMembers: [{ name: 'Bea Test', role: 'Youth' }]
    },
    mentor: {
        isEnrolled: true,
        hasActiveMentor: true,
        mentorName: 'Gina Mentor',
        matchStartDate: '2025-09-15',
        hasMeeting: true,
        lastMeetingDate: '2026-11-16',
        lastMeetingHours: 1,
        daysSinceLastMeeting: 23,
        earlierMeetingDates: ['2026-11-02'],
        showMeetingWarning: true,
        meetingWarning: 'No meeting for 23 days (over 3 weeks)'
    },
    studyHall: {
        isEnrolled: true,
        termName: 'Fall 2026',
        hasStartedSession: true,
        lastSessionDate: '2026-12-05',
        attendedLastSession: false,
        attendedCount: 11,
        totalSessions: 13
    }
};

const NOT_ENROLLED = { personName: 'Gina Mentor', personTags: ['Mentor'], isEnrolled: false, enrollments: [], household: null, mentor: null, studyHall: null };

function render() {
    const element = createElement('c-youth-summary', { is: YouthSummary });
    element.recordId = '001000000000001AAA';
    document.body.appendChild(element);
    return element;
}

function text(element) {
    return element.shadowRoot.textContent.replace(/\s+/g, ' ');
}

describe('c-youth-summary', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
    });

    it('shows a spinner while loading', () => {
        const element = render();
        expect(element.shadowRoot.querySelector('lightning-spinner')).not.toBeNull();
    });

    it('renders every panel for an enrolled youth', async () => {
        const element = render();
        getSummary.emit(ENROLLED);
        await Promise.resolve();

        const content = text(element);
        // Warning banner first, then the at-a-glance strip
        expect(content).toContain('No meeting for 23 days (over 3 weeks)');
        expect(content).toContain('Gina Mentor');
        expect(content).toContain('23 days ago');
        expect(content).toContain('Not attended');
        // Household as one list: guardian tagged with phone, then the other member
        expect(content).toContain('Test (Oak St)');
        expect(content).toContain('Carla Test');
        expect(content).toContain('555-0111');
        expect(content).toContain('Bea Test');
        const badgeLabels = [...element.shadowRoot.querySelectorAll('lightning-badge')].map((b) => b.label);
        expect(badgeLabels.filter((label) => label === 'Guardian').length).toBe(1);
        // 'Youth' twice: the person's own tag at the top, and Bea's tag in the household list
        expect(badgeLabels.filter((label) => label === 'Youth').length).toBe(2);
        const initials = [...element.shadowRoot.querySelectorAll('lightning-avatar')].map((a) => a.initials);
        expect(initials).toEqual(['CT', 'BT']);
        // Programs: waitlist text, status badges
        expect(content).toContain('(65 days)');
        // Study Hall count
        expect(content).toContain('11 of 13');
        expect(element.shadowRoot.querySelector('lightning-progress-bar').value).toBe(85);
        // Never a birthdate or referral source field
        expect(content.toLowerCase()).not.toContain('birth');
        expect(content.toLowerCase()).not.toContain('referral');
    });

    it('shows only "Not enrolled in a program" for a person with no enrollment', async () => {
        const element = render();
        getSummary.emit(NOT_ENROLLED);
        await Promise.resolve();

        const content = text(element);
        expect(content).toContain('Not enrolled in a program');
        const badgeLabels = [...element.shadowRoot.querySelectorAll('lightning-badge')].map((b) => b.label);
        expect(badgeLabels).toEqual(['Mentor']);
        expect(content).not.toContain('Household');
        expect(content).not.toContain('Last Saturday');
        expect(element.shadowRoot.querySelector('.glance')).toBeNull();
    });

    it('says "not in mentoring" for a Study Hall only youth', async () => {
        const element = render();
        getSummary.emit({
            ...ENROLLED,
            enrollments: [ENROLLED.enrollments[0]],
            mentor: { isEnrolled: false, hasActiveMentor: false, hasMeeting: false, earlierMeetingDates: [], showMeetingWarning: false }
        });
        await Promise.resolve();

        const content = text(element);
        expect(content).toContain('Not enrolled in One-to-One Mentoring');
        expect(content).toContain('Not in mentoring');
        expect(content).not.toContain('No active mentor');
        expect(content).not.toContain('No meeting recorded');
    });

    it('shows the error message from Apex', async () => {
        const element = render();
        getSummary.error({ message: 'The youth summary is only available on a person record.' });
        await Promise.resolve();

        expect(text(element)).toContain('The youth summary is only available on a person record.');
    });
});

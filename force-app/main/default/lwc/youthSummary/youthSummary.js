import { LightningElement, api, wire } from 'lwc';
import getSummary from '@salesforce/apex/YouthSummaryController.getSummary';

// Badge colour per enrollment status. Colour is a visual hint only: the badge always shows the status text.
const STATUS_BADGE_CLASS = {
    'In Progress': 'slds-theme_success',
    Waitlisted: 'slds-theme_warning'
};

/**
 * Read-only youth summary on a person account page.
 * Display only: every rule (21-day flag, waiting days, this term, last Saturday) is computed in Apex;
 * the getters below only arrange and word the values Apex returns.
 */
export default class YouthSummary extends LightningElement {
    @api recordId;

    summary;
    errorMessage;

    @wire(getSummary, { accountId: '$recordId' })
    wiredSummary({ data, error }) {
        if (data) {
            this.summary = data;
            this.errorMessage = undefined;
        } else if (error) {
            this.summary = undefined;
            this.errorMessage = error?.body?.message || 'The youth summary could not be loaded.';
        }
    }

    get isLoading() {
        return !this.summary && !this.errorMessage;
    }

    get hasPersonTags() {
        return (this.summary?.personTags || []).length > 0;
    }

    // ---------- At a glance ----------

    get glanceMentor() {
        const mentor = this.summary?.mentor;
        if (mentor?.hasActiveMentor) {
            return mentor.mentorName;
        }
        return this.notInMentoring ? 'Not in mentoring' : 'None';
    }

    get glanceLastMeeting() {
        if (this.summary?.mentor?.hasMeeting) {
            return this.daysAgoText;
        }
        return this.notInMentoring ? 'Not in mentoring' : 'None';
    }

    /** No One-to-One enrollment and nothing to show (no mentor, no meeting). */
    get notInMentoring() {
        const mentor = this.summary?.mentor;
        return !!mentor && !mentor.isEnrolled && !mentor.hasActiveMentor && !mentor.hasMeeting;
    }

    get glanceLastSaturday() {
        const studyHall = this.summary?.studyHall;
        if (!studyHall?.isEnrolled) {
            return 'Not in Study Hall';
        }
        if (!studyHall.hasStartedSession) {
            return 'No session yet';
        }
        return this.attendanceLabel;
    }

    /** "today", "1 day ago", "6 days ago", from the day count Apex returns. */
    get daysAgoText() {
        const days = this.summary?.mentor?.daysSinceLastMeeting;
        if (days === 0) {
            return 'today';
        }
        return days === 1 ? '1 day ago' : days + ' days ago';
    }

    // ---------- Panels ----------

    get enrollments() {
        return (this.summary?.enrollments || []).map((enrollment) => ({
            ...enrollment,
            key: enrollment.enrollmentId,
            badgeClass: STATUS_BADGE_CLASS[enrollment.status] || ''
        }));
    }

    /** Guardians first (with phone), then the other members, each with a role tag. */
    get members() {
        const household = this.summary?.household;
        const guardians = (household?.guardians || []).map((guardian) => ({
            name: guardian.name,
            phone: guardian.phone,
            role: 'Guardian'
        }));
        const others = (household?.otherMembers || []).map((member) => ({ name: member.name, phone: null, role: member.role }));
        return [...guardians, ...others].map((member, index) => ({
            ...member,
            key: 'member-' + index,
            initials: initialsOf(member.name)
        }));
    }

    get noGuardian() {
        return !this.summary?.household?.hasGuardian;
    }

    get earlierMeetings() {
        return (this.summary?.mentor?.earlierMeetingDates || []).map((meetingDate) => ({ key: meetingDate, value: meetingDate }));
    }

    get hasEarlierMeetings() {
        return this.earlierMeetings.length > 0;
    }

    get attendanceLabel() {
        return this.summary?.studyHall?.attendedLastSession ? 'Attended' : 'Not attended';
    }

    get attendanceBadgeClass() {
        return this.summary?.studyHall?.attendedLastSession ? 'slds-theme_success' : 'slds-theme_warning';
    }

    get termLabel() {
        const termName = this.summary?.studyHall?.termName;
        return termName ? 'This term (' + termName + ')' : 'This term';
    }

    /** Width of the progress bar, from the two counts Apex returns. */
    get attendancePercent() {
        const studyHall = this.summary?.studyHall;
        if (!studyHall || !studyHall.totalSessions) {
            return 0;
        }
        return Math.round((studyHall.attendedCount / studyHall.totalSessions) * 100);
    }
}

/** "Ana Test" -> "AT", for the avatar. */
function initialsOf(name) {
    return (name || '')
        .split(' ')
        .filter((part) => part)
        .slice(0, 2)
        .map((part) => part.charAt(0).toUpperCase())
        .join('');
}

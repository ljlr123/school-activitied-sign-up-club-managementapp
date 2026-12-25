export type Role = 'student' | 'club_admin' | 'system_admin';
export type ActivityState = 'draft' | 'open' | 'offline';
export type SignupState = 'active' | 'cancelled' | 'removed';
export type ActivityPhase = 'draft' | 'upcoming' | 'signing' | 'signup_closed' | 'ended' | 'offline';

export interface User {
  id: string;
  name: string;
  studentId: string;
  role: Role;
  roles: Role[];
  college: string;
  managedClubIds: string[];
}

export interface Club {
  id: string;
  name: string;
  intro: string;
  adminIds: string[];
  accent: string;
}

export interface Activity {
  id: string;
  clubId: string;
  title: string;
  summary: string;
  location: string;
  startAt: number;
  endAt: number;
  signStartAt: number;
  signEndAt: number;
  capacity: number;
  state: ActivityState;
  tag: string;
  createdAt: number;
  removedByMe: boolean;
}

export interface Signup {
  id: string;
  activityId: string;
  userId: string;
  state: SignupState;
  createdAt: number;
  cancelledAt: number;
  checkedIn: boolean;
}

export interface OpResult {
  ok: boolean;
  code: string;
  message: string;
}

export interface CreateResult extends OpResult {
  activityId: string;
}

export interface RosterEntry {
  signupId: string;
  userId: string;
  name: string;
  studentId: string;
  college: string;
  createdAt: number;
  checkedIn: boolean;
}

export interface SignupHistoryEntry {
  signupId: string;
  activityId: string;
  activityTitle: string;
  clubId: string;
  clubName: string;
  userId: string;
  name: string;
  studentId: string;
  college: string;
  state: SignupState;
  createdAt: number;
  cancelledAt: number;
  removedAt: number;
  removedBy: string;
  removedByName: string;
  checkedIn: boolean;
}

export function activityPhase(activity: Activity, now: number): ActivityPhase {
  if (activity.state === 'draft') {
    return 'draft';
  }
  if (activity.state === 'offline') {
    return 'offline';
  }
  if (now < activity.signStartAt) {
    return 'upcoming';
  }
  if (now <= activity.signEndAt) {
    return 'signing';
  }
  if (now < activity.startAt) {
    return 'signup_closed';
  }
  return 'ended';
}

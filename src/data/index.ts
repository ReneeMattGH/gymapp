import { LocalRepository } from './LocalRepository';
import type { GymRepository } from './repository';

// Local mode: all records live in SQLite on this device. The Supabase
// repository is kept in the tree and can be swapped back in here once the
// project credentials and migrations exist — screens depend only on
// `GymRepository`, so nothing else changes.
export const setupRequired = false;

export const repository: GymRepository = new LocalRepository();

export type { GymRepository };

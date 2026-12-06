import { Router } from 'express';
import { z } from 'zod';
import { AppError } from '../errors.js';
import type { AuthService } from '../services/auth.js';
import type { NewParkingSpot } from '../types.js';
import type { Repository } from '../store/types.js';
import { UNIVERSITIES } from '../universities.js';
import { requireAdmin, requireAuth } from './auth-middleware.js';

export const universitySchema = z.enum(UNIVERSITIES);

export const spotSchema = z.object({
  name: z.string().trim().min(2).max(160),
  landmark: z.string().trim().min(2).max(200),
  address: z.string().trim().min(2).max(240),
  latitude: z.number().min(-90).max(90),
  longitude: z.number().min(-180).max(180),
  hourlyRate: z.number().int().positive().max(1_000_000),
  totalSpaces: z.number().int().positive().max(10_000),
  vehicleTypes: z.string().trim().min(1).max(120),
  rating: z.number().min(0).max(5),
  isCovered: z.boolean(),
  university: universitySchema.nullable().optional(),
});

const updateSpotSchema = spotSchema.partial().refine(
  (value) => Object.keys(value).length > 0,
  'At least one field is required',
);

const idSchema = z.string().uuid();

export function spotsRouter(repo: Repository, auth: AuthService) {
  const router = Router();

  router.get('/', async (req, res) => {
    let spots = await repo.listSpots();
    const query = String(req.query.q ?? '').trim().toLowerCase();
    if (query) {
      spots = spots.filter((spot) =>
        [spot.name, spot.landmark, spot.address].some((value) =>
          value.toLowerCase().includes(query),
        ),
      );
    }
    if (req.query.covered === 'true' || req.query.covered === 'false') {
      const covered = req.query.covered === 'true';
      spots = spots.filter((spot) => spot.isCovered === covered);
    }
    const maxRate = Number(req.query.maxRate);
    if (Number.isFinite(maxRate) && maxRate > 0) {
      spots = spots.filter((spot) => spot.hourlyRate <= maxRate);
    }
    res.json({ spots });
  });

  router.get('/:id', async (req, res) => {
    const id = idSchema.parse(req.params.id);
    const spot = await repo.getSpot(id);
    if (!spot) throw new AppError(404, 'Parking spot not found', 'SPOT_NOT_FOUND');
    res.json({ spot });
  });

  router.post('/', requireAuth(auth), requireAdmin, async (req, res) => {
    const input = spotSchema.parse(req.body);
    const spot = await repo.createSpot({
      ...input,
      ownerId: req.user!.userId,
      university: input.university ?? null,
    } satisfies NewParkingSpot);
    res.status(201).json({ spot });
  });

  router.patch('/:id', requireAuth(auth), requireAdmin, async (req, res) => {
    const id = idSchema.parse(req.params.id);
    const update = updateSpotSchema.parse(req.body);
    const spot = await repo.updateSpot(id, update);
    if (!spot) {
      const existing = await repo.getSpot(id);
      if (existing) {
        throw new AppError(
          409,
          `Total spaces cannot be lower than the ${existing.availableSpaces} spaces currently held`,
          'SPOT_CAPACITY_CONFLICT',
        );
      }
      throw new AppError(404, 'Parking spot not found', 'SPOT_NOT_FOUND');
    }
    res.json({ spot });
  });

  router.delete('/:id', requireAuth(auth), requireAdmin, async (req, res) => {
    const id = idSchema.parse(req.params.id);
    try {
      const deleted = await repo.deleteSpot(id);
      if (!deleted) throw new AppError(404, 'Parking spot not found', 'SPOT_NOT_FOUND');
      res.status(204).end();
    } catch (error) {
      if ((error as { code?: string }).code === '23503') {
        throw new AppError(
          409,
          'This parking spot has reservations and cannot be deleted',
          'SPOT_IN_USE',
        );
      }
      throw error;
    }
  });

  return router;
}

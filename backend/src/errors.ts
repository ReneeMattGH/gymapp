import type { NextFunction, Request, RequestHandler, Response } from 'express';
import { ZodError } from 'zod';
import type { Logger } from 'pino';

export class AppError extends Error {
  constructor(
    readonly status: number,
    readonly code: string,
    message: string,
    options?: { cause?: unknown },
  ) {
    super(message, options);
    this.name = 'AppError';
  }
}

export const badRequest = (code: string, message: string) => new AppError(400, code, message);
export const unauthorized = (message = 'Authentication required.') =>
  new AppError(401, 'unauthorized', message);
export const forbidden = (message = 'You cannot perform this action.') =>
  new AppError(403, 'forbidden', message);
export const notFound = (message = 'Not found.') => new AppError(404, 'not_found', message);
export const conflict = (code: string, message: string) => new AppError(409, code, message);
export const tooManyRequests = (code: string, message: string) =>
  new AppError(429, code, message);
export const serviceUnavailable = (code: string, message: string, cause?: unknown) =>
  new AppError(503, code, message, cause === undefined ? undefined : { cause });

/** Wraps an async handler so rejected promises reach the error middleware. */
export function asyncHandler(
  handler: (req: Request, res: Response, next: NextFunction) => Promise<unknown>,
): RequestHandler {
  return (req, res, next) => {
    handler(req, res, next).catch(next);
  };
}

export function notFoundHandler(_req: Request, res: Response): void {
  res.status(404).json({ error: { code: 'not_found', message: 'Route not found.' } });
}

export function createErrorHandler(logger: Logger) {
  return (error: unknown, _req: Request, res: Response, _next: NextFunction): void => {
    if (res.headersSent) {
      return;
    }
    // Body-parser errors (bad JSON, oversized body, bad charset) carry a
    // `type` and a 4xx status. They are client errors, never a server fault.
    if (typeof error === 'object' && error !== null && 'type' in error) {
      const type = (error as { type?: unknown }).type;
      const status = (error as { status?: unknown }).status;
      if (type === 'entity.parse.failed') {
        res.status(400).json({ error: { code: 'invalid_json', message: 'The request body is not valid JSON.' } });
        return;
      }
      if (type === 'entity.too.large') {
        res.status(413).json({ error: { code: 'payload_too_large', message: 'The request body is too large.' } });
        return;
      }
      if (typeof status === 'number' && status >= 400 && status < 500) {
        res.status(status).json({ error: { code: 'bad_request', message: 'The request could not be read.' } });
        return;
      }
    }
    if (error instanceof ZodError) {
      res.status(400).json({
        error: {
          code: 'validation_error',
          message: 'The request body is invalid.',
          fields: error.issues.map((issue) => ({
            field: issue.path.join('.'),
            message: issue.message,
          })),
        },
      });
      return;
    }
    if (error instanceof AppError) {
      res.status(error.status).json({ error: { code: error.code, message: error.message } });
      return;
    }
    logger.error({ err: error }, 'unhandled request error');
    res.status(500).json({ error: { code: 'internal_error', message: 'Something went wrong.' } });
  };
}

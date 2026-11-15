'use server';

import { PrismaClient } from '@prisma/client';

const prisma = new PrismaClient();

export async function getProgramById(id: string) {
  try {
    const program = await prisma.program.findUnique({
      where: { id },
      include: {
        weeks: {
          include: {
            days: {
              include: {
                workout: true
              }
            }
          }
        }
      }
    });
    return program;
  } catch (e) {
    console.error(e);
    return null;
  }
}

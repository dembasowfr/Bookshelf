import { execFileSync } from 'child_process';
import { randomBytes, scryptSync, timingSafeEqual } from 'crypto';
import * as dotenv from 'dotenv';
import { existsSync } from 'fs';
import * as path from 'path';
import { PrismaClient } from '@prisma/client';

dotenv.config({ path: path.resolve(process.cwd(), '.env') });
dotenv.config({ path: path.resolve(process.cwd(), '../.env') });

function hashPassword(password: string): string {
  const salt = randomBytes(16).toString('hex');
  const derivedKey = scryptSync(password, salt, 64).toString('hex');
  return `${salt}:${derivedKey}`;
}

function verifyPassword(password: string, storedHash: string | null): boolean {
  if (!storedHash) return false;
  const parts = storedHash.split(':');
  if (parts.length !== 2) return false;
  const [salt, keyHex] = parts;
  const derivedBuffer = scryptSync(password, salt, 64);
  const keyBuffer = Buffer.from(keyHex, 'hex');
  if (derivedBuffer.length !== keyBuffer.length) return false;
  return timingSafeEqual(derivedBuffer, keyBuffer);
}

async function main() {
  const prisma = new PrismaClient({
    datasources: {
      db: {
        url:
          process.env.DATABASE_URL ||
          'postgresql://bookshelf:bookshelf@localhost:5433/bookshelf',
      },
    },
  });

  try {
    const existingBooks = await prisma.book.count();
    if (existingBooks === 0) {
      const candidates = [
        process.env.BOOK_SEED_FILE,
        path.resolve(process.cwd(), 'bookshelf-books-seed.sql'),
        path.resolve(process.cwd(), '../bookshelf-books-seed.sql'),
      ].filter((p): p is string => Boolean(p));

      const seedFile = candidates.find((p) => existsSync(p));
      if (seedFile) {
        // eslint-disable-next-line no-console
        console.log(`Seeding books from ${seedFile}...`);
        execFileSync(
          'npx',
          [
            '--no-install',
            'prisma',
            'db',
            'execute',
            '--file',
            seedFile,
            '--schema',
            'prisma/schema.prisma',
          ],
          { stdio: 'inherit', env: process.env },
        );
        const seededCount = await prisma.book.count();
        // eslint-disable-next-line no-console
        console.log(`Seed complete: ${seededCount} books in catalogue.`);
      } else {
        // eslint-disable-next-line no-console
        console.warn('No bookshelf-books-seed.sql found; skipping book seed.');
      }
    } else {
      // eslint-disable-next-line no-console
      console.log(
        `Catalogue already seeded (${existingBooks} books); skipping seed.`,
      );
    }

    if (process.env.SEED_DEMO_USER !== 'false') {
      const demoEmail = (
        process.env.DEMO_USER_EMAIL || 'demo@bookshelf.local'
      )
        .trim()
        .toLowerCase();
      const demoPassword =
        process.env.DEMO_USER_PASSWORD || 'Demo1234!';

      let demoUser = await prisma.user.findUnique({
        where: { email: demoEmail },
      });

      if (!demoUser) {
        demoUser = await prisma.user.create({
          data: {
            firstName: 'Demo',
            lastName: 'Reader',
            email: demoEmail,
            sub: `local:${demoEmail}`,
            passwordHash: hashPassword(demoPassword),
            profileImgUrl: '',
          },
        });
        // eslint-disable-next-line no-console
        console.log(`Created demo account: ${demoEmail}`);
      } else if (!verifyPassword(demoPassword, demoUser.passwordHash)) {
        demoUser = await prisma.user.update({
          where: { id: demoUser.id },
          data: { passwordHash: hashPassword(demoPassword) },
        });
        // eslint-disable-next-line no-console
        console.log(`Updated demo account credentials: ${demoEmail}`);
      }

      const publicShelfCount = await prisma.bookshelf.count({
        where: { visible: 'PUBLIC' },
      });
      if (publicShelfCount === 0) {
        const sampleBooks = await prisma.book.findMany({
          orderBy: { title: 'asc' },
          take: 4,
          select: { id: true },
        });
        await prisma.bookshelf.create({
          data: {
            name: 'BookShelf Staff Picks',
            description: 'Curated starter shelf from the BookShelf catalogue.',
            visible: 'PUBLIC',
            userId: demoUser.id,
            books: {
              create: sampleBooks.map((b) => ({ bookId: b.id })),
            },
          },
        });
        // eslint-disable-next-line no-console
        console.log('Created starter public bookshelf.');
      }
    }
  } finally {
    await prisma.$disconnect();
  }
}

main().catch((err) => {
  // eslint-disable-next-line no-console
  console.error('Bootstrap seed failed:', err);
  process.exit(1);
});

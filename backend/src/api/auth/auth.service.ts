import {
  ConflictException,
  Injectable,
  UnauthorizedException,
} from '@nestjs/common';
import { JwtService } from '@nestjs/jwt';
import { randomBytes, scryptSync, timingSafeEqual } from 'crypto';
import { OAuth2Client } from 'google-auth-library';

import { PrismaService } from '../../prisma/prisma.service';
import { SignInDto, SignUpDto } from './dto/auth.dto';
import { ReqUserDto } from './dto/req-user.dto';

export function hashPassword(password: string): string {
  const salt = randomBytes(16).toString('hex');
  const derivedKey = scryptSync(password, salt, 64).toString('hex');
  return `${salt}:${derivedKey}`;
}

export function verifyPassword(password: string, storedHash: string): boolean {
  const parts = storedHash.split(':');
  if (parts.length !== 2) return false;
  const [salt, keyHex] = parts;
  const derivedBuffer = scryptSync(password, salt, 64);
  const keyBuffer = Buffer.from(keyHex, 'hex');
  if (derivedBuffer.length !== keyBuffer.length) return false;
  return timingSafeEqual(derivedBuffer, keyBuffer);
}

function toSafeUser(user: any): ReqUserDto {
  if (!user) return user;
  const { passwordHash: _passwordHash, ...safe } = user;
  return safe;
}

@Injectable()
export class AuthService {
  constructor(
    private readonly prisma: PrismaService,
    private jwtService: JwtService,
  ) {}

  async login(
    userId: string,
  ): Promise<{ user: ReqUserDto; access_token: string }> {
    const user = await this.prisma.user.findUnique({
      where: {
        id: userId,
      },
    });

    const safeUser = toSafeUser(user);

    return {
      user: safeUser,
      access_token: this.jwtService.sign(safeUser),
    };
  }

  async signUp(
    dto: SignUpDto,
  ): Promise<{ user: ReqUserDto; access_token: string }> {
    const email = dto.email.trim().toLowerCase();
    const existing = await this.prisma.user.findUnique({
      where: { email },
    });

    if (existing) {
      throw new ConflictException('An account with this email already exists');
    }

    const user = await this.prisma.user.create({
      data: {
        firstName: dto.firstName.trim(),
        lastName: dto.lastName.trim(),
        email,
        sub: `local:${email}`,
        passwordHash: hashPassword(dto.password),
        profileImgUrl: '',
      },
    });

    const safeUser = toSafeUser(user);

    return {
      user: safeUser,
      access_token: this.jwtService.sign(safeUser),
    };
  }

  async signIn(
    dto: SignInDto,
  ): Promise<{ user: ReqUserDto; access_token: string }> {
    const email = dto.email.trim().toLowerCase();
    const user = await this.prisma.user.findUnique({
      where: { email },
    });

    if (
      !user ||
      !user.passwordHash ||
      !verifyPassword(dto.password, user.passwordHash)
    ) {
      throw new UnauthorizedException('Invalid email or password');
    }

    const safeUser = toSafeUser(user);

    return {
      user: safeUser,
      access_token: this.jwtService.sign(safeUser),
    };
  }

  async validateGoogleToken(token: string): Promise<ReqUserDto> {
    const client = new OAuth2Client(process.env.GAUTH_CLIENT_ID);

    try {
      const ticket = await client.verifyIdToken({
        idToken: token,
        audience: process.env.GAUTH_CLIENT_ID,
      });

      const payload = ticket.getPayload();

      // Check if user exists in database
      const existingUser = await this.prisma.user.findUnique({
        where: {
          sub: payload.sub,
        },
      });

      // If user exists update user info
      // If user does not exist create user
      if (existingUser) {
        const updated = await this.prisma.user.update({
          where: {
            sub: payload.sub,
          },
          data: {
            firstName: payload.given_name,
            lastName: payload.family_name,
            profileImgUrl: payload.picture,
          },
        });
        return toSafeUser(updated);
      } else {
        const created = await this.prisma.user.create({
          data: {
            sub: payload.sub,
            firstName: payload.given_name,
            lastName: payload.family_name,
            profileImgUrl: payload.picture,
          },
        });
        return toSafeUser(created);
      }
    } catch (error) {
      return error;
    }
  }
}

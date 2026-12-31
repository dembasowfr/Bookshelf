import { Body, Controller, Get, Post, Req, Res, UseGuards } from '@nestjs/common';
import { Request, Response } from 'express';
import { GetUser } from '../users/decorator/get-user.decorator';
import { AuthService } from './auth.service';
import { SignInDto, SignUpDto } from './dto/auth.dto';
import { AuthenticatedDto } from './dto/req-user.dto';
import { GoogleClientGuard, JwtAuthGuard } from './guards';

export const AUTH_COOKIE_NAME = 'bookshelf_token';

function setAuthCookie(req: Request, res: Response, token: string) {
  const isHttps =
    req.secure || req.headers['x-forwarded-proto'] === 'https';
  res.cookie(AUTH_COOKIE_NAME, token, {
    httpOnly: true,
    secure: isHttps,
    sameSite: isHttps ? 'none' : 'lax',
    path: '/',
    maxAge: 1000 * 60 * 60 * 24,
  });
}

@Controller('auth')
export class AuthController {
  constructor(private readonly authService: AuthService) {}

  @Post('signup')
  async signUp(
    @Body() dto: SignUpDto,
    @Req() req: Request,
    @Res({ passthrough: true }) res: Response,
  ): Promise<AuthenticatedDto> {
    const result = await this.authService.signUp(dto);
    setAuthCookie(req, res, result.access_token);
    return result;
  }

  @Post('signin')
  async signIn(
    @Body() dto: SignInDto,
    @Req() req: Request,
    @Res({ passthrough: true }) res: Response,
  ): Promise<AuthenticatedDto> {
    const result = await this.authService.signIn(dto);
    setAuthCookie(req, res, result.access_token);
    return result;
  }

  @Post('logout')
  logout(@Req() req: Request, @Res({ passthrough: true }) res: Response) {
    const isHttps =
      req.secure || req.headers['x-forwarded-proto'] === 'https';
    res.clearCookie(AUTH_COOKIE_NAME, {
      httpOnly: true,
      secure: isHttps,
      sameSite: isHttps ? 'none' : 'lax',
      path: '/',
    });
    return { ok: true };
  }

  @UseGuards(GoogleClientGuard)
  @Post('/login')
  async login(
    @GetUser('id') userId: string,
    @Req() req: Request,
    @Res({ passthrough: true }) res: Response,
  ): Promise<AuthenticatedDto> {
    const result = await this.authService.login(userId);
    setAuthCookie(req, res, result.access_token);
    return result;
  }

  @UseGuards(JwtAuthGuard)
  @Get('user')
  getUser(@Req() req: Request) {
    return req.user;
  }
}

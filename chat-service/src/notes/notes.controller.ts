import {
  Body,
  Controller,
  Delete,
  Get,
  Headers,
  HttpCode,
  Inject,
  Param,
  ParseUUIDPipe,
  Post,
  Put,
  Query,
  Req,
  Res,
} from '@nestjs/common';
import type { Response } from 'express';
import type { ChatRequest } from '../chat/chat.guard.js';
import { readPresetGifFile } from './gif-catalog.js';
import { GifQueryDto, ReplyNoteDto, UpsertNoteDto } from './notes.dto.js';
import { NotesService } from './notes.service.js';

@Controller('chat')
export class NotesController {
  constructor(@Inject(NotesService) private readonly service: NotesService) {}

  @Get('notes')
  list(@Req() req: ChatRequest, @Headers('authorization') token: string) {
    return this.service.list(req.user.userId, token);
  }

  @Put('notes/me')
  upsert(
    @Req() req: ChatRequest,
    @Body() body: UpsertNoteDto,
    @Headers('authorization') token: string,
  ) {
    return this.service.upsert(req.user.userId, body, token);
  }

  @Delete('notes/me')
  @HttpCode(204)
  async remove(@Req() req: ChatRequest, @Headers('authorization') token: string): Promise<void> {
    await this.service.remove(req.user.userId, token);
  }

  @Get('notes/gifs')
  gifs(@Query() query: GifQueryDto) {
    return this.service.gifs(query.q);
  }

  @Post('notes/:id/replies')
  @HttpCode(200)
  reply(
    @Req() req: ChatRequest,
    @Param('id', ParseUUIDPipe) id: string,
    @Body() body: ReplyNoteDto,
    @Headers('authorization') token: string,
  ) {
    return this.service.reply(req.user.userId, id, body, token);
  }

  @Get('gifs/:file')
  gifAsset(@Param('file') file: string, @Res() res: Response): void {
    const bytes = readPresetGifFile(file);
    res.setHeader('Content-Type', 'image/gif');
    res.setHeader('Cache-Control', 'public, max-age=86400');
    res.setHeader('X-Content-Type-Options', 'nosniff');
    res.status(200).send(bytes);
  }
}

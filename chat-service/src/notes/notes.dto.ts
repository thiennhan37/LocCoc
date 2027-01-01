import { Transform } from 'class-transformer';
import { IsOptional, IsString, IsUUID, MaxLength, registerDecorator } from 'class-validator';
import { normalizePresetGifUrl } from './gif-catalog.js';

function NoteContent(): PropertyDecorator {
  return (object, propertyName) =>
    registerDecorator({
      name: 'noteContent',
      target: object.constructor,
      propertyName: String(propertyName),
      validator: {
        validate(value: unknown): boolean {
          if (value === undefined || value === null) return true;
          if (typeof value !== 'string') return false;
          const length = [...value].length;
          return length >= 1 && length <= 60 && !value.includes('\0');
        },
        defaultMessage: () => 'content must contain 1 to 60 Unicode characters',
      },
    });
}

function PresetGifPath(): PropertyDecorator {
  return (object, propertyName) =>
    registerDecorator({
      name: 'presetGifPath',
      target: object.constructor,
      propertyName: String(propertyName),
      validator: {
        validate(value: unknown): boolean {
          if (value === undefined || value === null) return true;
          return typeof value === 'string' && normalizePresetGifUrl(value) !== null;
        },
        defaultMessage: () => 'gifUrl must reference a preset GIF from /chat/gifs/<id>.gif',
      },
    });
}

function ReplyUnicodeText(): PropertyDecorator {
  return (object, propertyName) =>
    registerDecorator({
      name: 'replyUnicodeText',
      target: object.constructor,
      propertyName: String(propertyName),
      validator: {
        validate: (value: unknown) =>
          typeof value === 'string' &&
          [...value].length >= 1 &&
          [...value].length <= 2000 &&
          !value.includes('\0'),
        defaultMessage: () => 'text must contain 1 to 2000 Unicode characters',
      },
    });
}

export class UpsertNoteDto {
  @IsOptional()
  @Transform(({ value }: { value: unknown }) => {
    if (typeof value !== 'string') return value;
    const trimmed = value.trim();
    return trimmed.length === 0 ? null : trimmed;
  })
  @NoteContent()
  content?: string | null;

  @IsOptional()
  @Transform(({ value }: { value: unknown }) => {
    if (typeof value !== 'string') return value;
    const trimmed = value.trim();
    return trimmed.length === 0 ? null : trimmed;
  })
  @PresetGifPath()
  gifUrl?: string | null;
}

export class GifQueryDto {
  @IsOptional()
  @Transform(({ value }: { value: unknown }) => (typeof value === 'string' ? value.trim() : value))
  @IsString()
  @MaxLength(80)
  q?: string;
}

export class ReplyNoteDto {
  @Transform(({ value }: { value: unknown }) =>
    typeof value === 'string' ? value.toLowerCase() : value,
  )
  @IsUUID()
  clientMessageId!: string;

  @Transform(({ value }: { value: unknown }) => (typeof value === 'string' ? value.trim() : value))
  @IsString()
  @ReplyUnicodeText()
  text!: string;
}

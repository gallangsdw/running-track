import { Module } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { LocalStreamStorage } from './local-stream.storage';
import { R2StreamStorage } from './r2-stream.storage';
import { STREAM_STORAGE } from './stream-storage.interface';

@Module({
  providers: [
    {
      provide: STREAM_STORAGE,
      inject: [ConfigService],
      useFactory: (configService: ConfigService) => {
        const endpoint = configService.get<string>('R2_ENDPOINT')?.trim();
        const accessKeyId = configService.get<string>('R2_ACCESS_KEY_ID')?.trim();
        const secretAccessKey = configService
          .get<string>('R2_SECRET_ACCESS_KEY')
          ?.trim();
        const bucket =
          configService.get<string>('R2_BUCKET')?.trim() ||
          'running-track-streams';

        if (endpoint && accessKeyId && secretAccessKey) {
          return new R2StreamStorage({
            endpoint,
            accessKeyId,
            secretAccessKey,
            bucket,
          });
        }
        return new LocalStreamStorage();
      },
    },
  ],
  exports: [STREAM_STORAGE],
})
export class StreamStorageModule {}

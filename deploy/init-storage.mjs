// Chạy một lần mỗi khi deploy: tạo hai bucket và cho phép xem công khai ảnh hồ sơ.
// Ảnh bài đăng (bucket còn lại) luôn riêng tư, chỉ post-service đọc được.
import { createRequire } from 'node:module';
import { setTimeout as delay } from 'node:timers/promises';

const { S3Client, CreateBucketCommand, HeadBucketCommand, PutBucketPolicyCommand } =
  createRequire('/app/package.json')('@aws-sdk/client-s3');

const { S3_ENDPOINT, S3_ACCESS_KEY, S3_SECRET_KEY, PROFILE_BUCKET, POST_BUCKET } = process.env;
const client = new S3Client({
  endpoint: S3_ENDPOINT,
  region: 'us-east-1',
  forcePathStyle: true,
  maxAttempts: 1,
  credentials: { accessKeyId: S3_ACCESS_KEY, secretAccessKey: S3_SECRET_KEY },
});

async function ensureBucket(Bucket) {
  try {
    await client.send(new HeadBucketCommand({ Bucket }));
  } catch (error) {
    if (error.$metadata?.httpStatusCode !== 404) throw error;
    await client.send(new CreateBucketCommand({ Bucket }));
  }
}

async function main() {
  await ensureBucket(POST_BUCKET);
  await ensureBucket(PROFILE_BUCKET);
  await client.send(
    new PutBucketPolicyCommand({
      Bucket: PROFILE_BUCKET,
      Policy: JSON.stringify({
        Version: '2012-10-17',
        Statement: [
          {
            Effect: 'Allow',
            Principal: '*',
            Action: 's3:GetObject',
            Resource: `arn:aws:s3:::${PROFILE_BUCKET}/*`,
          },
        ],
      }),
    }),
  );
  console.log('Storage ready.');
}

// Kho ảnh cần vài giây để khởi động.
for (let attempt = 1; ; attempt++) {
  try {
    await main();
    break;
  } catch (error) {
    if (attempt === 30) throw error;
    await delay(2000);
  }
}
client.destroy();

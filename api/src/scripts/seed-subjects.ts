import mongoose from 'mongoose';
import { connectDatabase } from '../config/database.js';
import { loadEnvironment } from '../config/env.js';
import { Subject, normalizeSubjectNameValue } from '../modules/subjects/models/subject.js';

const catalog = [
  'Algebra', 'Calculus', 'Linear Algebra', 'Statistics', 'Probability',
  'Discrete Mathematics', 'Programming', 'Python', 'Java', 'JavaScript',
  'Data Structures and Algorithms', 'Database Management', 'Web Development',
  'Mobile Development', 'Artificial Intelligence', 'Machine Learning',
  'Cybersecurity', 'Computer Networks', 'Software Engineering', 'Physics',
  'Chemistry', 'Biology', 'English', 'French', 'Academic Writing', 'Economics',
  'Accounting', 'Marketing', 'Entrepreneurship', 'Project Management',
] as const;

async function main(): Promise<void> {
  const config = loadEnvironment();
  const target = new URL(config.MONGODB_URI);
  const database = target.pathname.replace(/^\//, '').split('/')[0];
  if (
    config.NODE_ENV === 'production' ||
    !['127.0.0.1', 'localhost', '::1'].includes(target.hostname) ||
    database !== 'studybuddy_demo'
  ) {
    throw new Error('Subject seed is restricted to the local studybuddy_demo database.');
  }

  await connectDatabase(config.MONGODB_URI);
  await Subject.init();
  const operations = catalog.map((name) => {
    const normalizedName = normalizeSubjectNameValue(name);
    const code = normalizedName
      .replace(/[^a-z0-9]+/g, '_')
      .replace(/^_|_$/g, '')
      .toUpperCase();
    return Subject.updateOne(
      { universityId: null, normalizedName },
      { $setOnInsert: { name, normalizedName, code, universityId: null, isActive: true } },
      { upsert: true },
    );
  });
  const result = await Promise.all(operations);
  const inserted = result.filter((item) => item.upsertedCount > 0).length;
  console.log(`Subject catalog ready: ${inserted} new subjects, ${catalog.length - inserted} already present.`);
}

main()
  .catch(() => {
    console.error('Subject catalog seed failed. It only targets local studybuddy_demo.');
    process.exitCode = 1;
  })
  .finally(async () => {
    await mongoose.disconnect();
  });

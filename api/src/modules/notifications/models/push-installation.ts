import mongoose, { Schema, Types, type Model } from 'mongoose';

export interface PushInstallationFields {
  fid: string;
  userId: Types.ObjectId;
}

const pushInstallationSchema = new Schema<PushInstallationFields>(
  {
    fid: { type: String, required: true },
    userId: { type: Schema.Types.ObjectId, ref: 'User', required: true },
  },
  { collection: 'pushInstallations', timestamps: true, versionKey: false },
);

pushInstallationSchema.index({ fid: 1 }, { unique: true });
pushInstallationSchema.index({ userId: 1 });

const existingModel = mongoose.models.PushInstallation as
  | Model<PushInstallationFields>
  | undefined;

export const PushInstallation =
  existingModel ??
  mongoose.model<PushInstallationFields>(
    'PushInstallation',
    pushInstallationSchema,
  );

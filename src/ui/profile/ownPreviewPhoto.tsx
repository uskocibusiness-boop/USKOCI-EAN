import type { ReactNode } from 'react';
import { ProfilePhoto } from '../media/ContextPhotos';

/**
 * The face drawer for the owner's own public preview (WI-12 / FA-080). Only the owner's own profile is read as owned media
 * and stands in with the owner's letters; every other face in the sheet (a review author) is read as someone else's photo
 * with that author's own stand-in, never the owner's letters or the owned-media path.
 */
export function ownPreviewPhoto(ownProfileId: string | null | undefined, ownName: string | null | undefined) {
  return function previewFace(profileId: string, size?: number, fallback?: ReactNode): ReactNode {
    return ownProfileId && profileId === ownProfileId
      ? <ProfilePhoto profileId={profileId} size={size} initial={ownName} own />
      : <ProfilePhoto profileId={profileId} size={size} fallback={fallback} />;
  };
}

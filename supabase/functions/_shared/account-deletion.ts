import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

type AdminClient = ReturnType<typeof createClient<any>>;

const bucketNames = ["plant-photos", "premium-payment-proofs", "avatars"];
const pageSize = 100;

export async function removeUserPhotos(
  admin: AdminClient,
  userId: string,
  bucketName: string,
): Promise<void> {
  async function collectFiles(folder: string): Promise<void> {
    for (;;) {
      const { data, error } = await admin.storage.from(bucketName).list(
        folder,
        { limit: pageSize, offset: 0 },
      );
      if (error) throw error;
      if (data.length === 0) break;

      const directories: string[] = [];
      const paths: string[] = [];
      for (const entry of data) {
        const path = `${folder}/${entry.name}`;
        if (entry.id === null) {
          directories.push(path);
        } else {
          paths.push(path);
        }
      }

      for (const directory of directories) {
        await collectFiles(directory);
      }
      for (let index = 0; index < paths.length; index += pageSize) {
        const { error: removeError } = await admin.storage
          .from(bucketName)
          .remove(paths.slice(index, index + pageSize));
        if (removeError) throw removeError;
      }

      if (paths.length === 0 && directories.length === 0) {
        throw new Error("Storage cleanup could not make progress.");
      }
    }
  }

  await collectFiles(userId);
}

export async function removeAllUserPhotos(
  admin: AdminClient,
  userId: string,
): Promise<void> {
  for (const bucketName of bucketNames) {
    await removeUserPhotos(admin, userId, bucketName);
  }
}

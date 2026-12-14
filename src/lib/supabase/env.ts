
export type SupabaseEnv = {
    url: string;
    publishableKey: string;
  };
  
  export function getSupabaseEnv(): SupabaseEnv {
    const url = process.env.NEXT_PUBLIC_SUPABASE_URL;
    const publishableKey =
      process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY;
  
    if (!url) {
      throw new Error(
        "Missing NEXT_PUBLIC_SUPABASE_URL. Check your .env.local file."
      );
    }
  
    if (!publishableKey) {
      throw new Error(
        "Missing NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY. Check your .env.local file."
      );
    }
  
    return { url, publishableKey };
  }
  
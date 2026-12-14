// Gerado automaticamente a partir do schema do banco. NÃO edite à mão.
// Regenerar: npm run gen:types (Supabase CLI) ou GEN_TYPES=1 npm run db:test

export type Json =
  | string
  | number
  | boolean
  | null
  | { [key: string]: Json | undefined }
  | Json[]

export type Database = {
  public: {
    Tables: {
      account_deletion_requests: {
        Row: {
          id: string
          user_id: string
          reason: string | null
          status: string
          processed_by: string | null
          processed_at: string | null
          created_at: string
        }
        Insert: {
          id?: string
          user_id: string
          reason?: string | null
          status?: string
          processed_by?: string | null
          processed_at?: string | null
          created_at?: string
        }
        Update: {
          id?: string
          user_id?: string
          reason?: string | null
          status?: string
          processed_by?: string | null
          processed_at?: string | null
          created_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "account_deletion_requests_user_id_fkey"
            columns: ["user_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      achievements: {
        Row: {
          id: string
          title: string
          description: string | null
          achievement_type: string
          threshold: number
          image_path: string | null
          is_active: boolean
          sort_order: number
          created_at: string
          updated_at: string
        }
        Insert: {
          id?: string
          title: string
          description?: string | null
          achievement_type: string
          threshold: number
          image_path?: string | null
          is_active?: boolean
          sort_order?: number
          created_at?: string
          updated_at?: string
        }
        Update: {
          id?: string
          title?: string
          description?: string | null
          achievement_type?: string
          threshold?: number
          image_path?: string | null
          is_active?: boolean
          sort_order?: number
          created_at?: string
          updated_at?: string
        }
        Relationships: [
        ]
      }
      activities: {
        Row: {
          id: string
          member_id: string
          created_by: string
          source: string
          client_request_id: string
          activity_date: string
          distance_km: number
          duration_seconds: number
          pace_seconds_per_km: number | null
          activity_type: string
          event_id: string | null
          notes: string | null
          image_path: string | null
          status: string
          reviewed_by: string | null
          reviewed_at: string | null
          rejection_reason: string | null
          created_at: string
          updated_at: string
        }
        Insert: {
          id?: string
          member_id: string
          created_by: string
          source: string
          client_request_id: string
          activity_date: string
          distance_km: number
          duration_seconds: number
          pace_seconds_per_km?: never
          activity_type: string
          event_id?: string | null
          notes?: string | null
          image_path?: string | null
          status?: string
          reviewed_by?: string | null
          reviewed_at?: string | null
          rejection_reason?: string | null
          created_at?: string
          updated_at?: string
        }
        Update: {
          id?: string
          member_id?: string
          created_by?: string
          source?: string
          client_request_id?: string
          activity_date?: string
          distance_km?: number
          duration_seconds?: number
          pace_seconds_per_km?: never
          activity_type?: string
          event_id?: string | null
          notes?: string | null
          image_path?: string | null
          status?: string
          reviewed_by?: string | null
          reviewed_at?: string | null
          rejection_reason?: string | null
          created_at?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "activities_event_id_fkey"
            columns: ["event_id"]
            isOneToOne: false
            referencedRelation: "events"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "activities_member_id_fkey"
            columns: ["member_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "activities_reviewed_by_fkey"
            columns: ["reviewed_by"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      activity_revisions: {
        Row: {
          id: string
          activity_id: string
          previous_values: Json
          new_values: Json
          reason: string
          changed_by: string | null
          changed_at: string
          created_at: string
        }
        Insert: {
          id?: string
          activity_id: string
          previous_values: Json
          new_values: Json
          reason: string
          changed_by?: string | null
          changed_at?: string
          created_at?: string
        }
        Update: {
          id?: string
          activity_id?: string
          previous_values?: Json
          new_values?: Json
          reason?: string
          changed_by?: string | null
          changed_at?: string
          created_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "activity_revisions_activity_id_fkey"
            columns: ["activity_id"]
            isOneToOne: false
            referencedRelation: "activities"
            referencedColumns: ["id"]
          },
        ]
      }
      admin_audit_logs: {
        Row: {
          id: string
          actor_id: string | null
          action: string
          entity_type: string
          entity_id: string | null
          details: Json
          created_at: string
        }
        Insert: {
          id?: string
          actor_id?: string | null
          action: string
          entity_type: string
          entity_id?: string | null
          details?: Json
          created_at?: string
        }
        Update: {
          id?: string
          actor_id?: string | null
          action?: string
          entity_type?: string
          entity_id?: string | null
          details?: Json
          created_at?: string
        }
        Relationships: [
        ]
      }
      app_settings: {
        Row: {
          id: number
          community_name: string
          tagline: string
          city: string
          logo_path: string | null
          hero_image_path: string | null
          about_text: string | null
          social_links: Json
          whatsapp: string | null
          participation_rules: string | null
          privacy_policy: string | null
          terms_text: string | null
          terms_version: string
          allow_reapply: boolean
          member_posts_enabled: boolean
          comments_enabled: boolean
          public_ranking_enabled: boolean
          public_members_enabled: boolean
          ranking_activity_types: string[]
          activity_backdate_limit_days: number
          updated_by: string | null
          created_at: string
          updated_at: string
        }
        Insert: {
          id?: number
          community_name?: string
          tagline?: string
          city?: string
          logo_path?: string | null
          hero_image_path?: string | null
          about_text?: string | null
          social_links?: Json
          whatsapp?: string | null
          participation_rules?: string | null
          privacy_policy?: string | null
          terms_text?: string | null
          terms_version?: string
          allow_reapply?: boolean
          member_posts_enabled?: boolean
          comments_enabled?: boolean
          public_ranking_enabled?: boolean
          public_members_enabled?: boolean
          ranking_activity_types?: string[]
          activity_backdate_limit_days?: number
          updated_by?: string | null
          created_at?: string
          updated_at?: string
        }
        Update: {
          id?: number
          community_name?: string
          tagline?: string
          city?: string
          logo_path?: string | null
          hero_image_path?: string | null
          about_text?: string | null
          social_links?: Json
          whatsapp?: string | null
          participation_rules?: string | null
          privacy_policy?: string | null
          terms_text?: string | null
          terms_version?: string
          allow_reapply?: boolean
          member_posts_enabled?: boolean
          comments_enabled?: boolean
          public_ranking_enabled?: boolean
          public_members_enabled?: boolean
          ranking_activity_types?: string[]
          activity_backdate_limit_days?: number
          updated_by?: string | null
          created_at?: string
          updated_at?: string
        }
        Relationships: [
        ]
      }
      challenge_participants: {
        Row: {
          challenge_id: string
          member_id: string
          joined_at: string
          completed_at: string | null
          created_at: string
        }
        Insert: {
          challenge_id: string
          member_id?: string
          joined_at?: string
          completed_at?: string | null
          created_at?: string
        }
        Update: {
          challenge_id?: string
          member_id?: string
          joined_at?: string
          completed_at?: string | null
          created_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "challenge_participants_challenge_id_fkey"
            columns: ["challenge_id"]
            isOneToOne: false
            referencedRelation: "challenges"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "challenge_participants_member_id_fkey"
            columns: ["member_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      challenges: {
        Row: {
          id: string
          title: string
          description: string | null
          image_path: string | null
          goal_type: string
          goal_value: number
          start_date: string
          end_date: string
          requires_enrollment: boolean
          status: string
          created_by: string | null
          created_at: string
          updated_at: string
        }
        Insert: {
          id?: string
          title: string
          description?: string | null
          image_path?: string | null
          goal_type: string
          goal_value: number
          start_date: string
          end_date: string
          requires_enrollment?: boolean
          status?: string
          created_by?: string | null
          created_at?: string
          updated_at?: string
        }
        Update: {
          id?: string
          title?: string
          description?: string | null
          image_path?: string | null
          goal_type?: string
          goal_value?: number
          start_date?: string
          end_date?: string
          requires_enrollment?: boolean
          status?: string
          created_by?: string | null
          created_at?: string
          updated_at?: string
        }
        Relationships: [
        ]
      }
      content_reports: {
        Row: {
          id: string
          post_id: string | null
          comment_id: string | null
          reported_by: string | null
          reason: string
          status: string
          resolved_by: string | null
          resolved_at: string | null
          created_at: string
        }
        Insert: {
          id?: string
          post_id?: string | null
          comment_id?: string | null
          reported_by?: string | null
          reason: string
          status?: string
          resolved_by?: string | null
          resolved_at?: string | null
          created_at?: string
        }
        Update: {
          id?: string
          post_id?: string | null
          comment_id?: string | null
          reported_by?: string | null
          reason?: string
          status?: string
          resolved_by?: string | null
          resolved_at?: string | null
          created_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "content_reports_comment_id_fkey"
            columns: ["comment_id"]
            isOneToOne: false
            referencedRelation: "post_comments"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "content_reports_post_id_fkey"
            columns: ["post_id"]
            isOneToOne: false
            referencedRelation: "posts"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "content_reports_reported_by_fkey"
            columns: ["reported_by"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "content_reports_resolved_by_fkey"
            columns: ["resolved_by"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      event_attendance: {
        Row: {
          id: string
          event_id: string
          member_id: string
          confirmation_status: string
          attendance_status: string
          checked_by: string | null
          checked_at: string | null
          created_at: string
          updated_at: string
        }
        Insert: {
          id?: string
          event_id: string
          member_id: string
          confirmation_status?: string
          attendance_status?: string
          checked_by?: string | null
          checked_at?: string | null
          created_at?: string
          updated_at?: string
        }
        Update: {
          id?: string
          event_id?: string
          member_id?: string
          confirmation_status?: string
          attendance_status?: string
          checked_by?: string | null
          checked_at?: string | null
          created_at?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "event_attendance_checked_by_fkey"
            columns: ["checked_by"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "event_attendance_event_id_fkey"
            columns: ["event_id"]
            isOneToOne: false
            referencedRelation: "events"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "event_attendance_member_id_fkey"
            columns: ["member_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      events: {
        Row: {
          id: string
          title: string
          description: string | null
          instructions: string | null
          starts_at: string
          ends_at: string | null
          location: string
          address: string | null
          latitude: number | null
          longitude: number | null
          planned_distance_km: number | null
          event_type: string
          image_path: string | null
          capacity: number | null
          visibility: string
          organizer_id: string | null
          status: string
          cancel_reason: string | null
          created_by: string | null
          created_at: string
          updated_at: string
          reminder_sent_at: string | null
        }
        Insert: {
          id?: string
          title: string
          description?: string | null
          instructions?: string | null
          starts_at: string
          ends_at?: string | null
          location: string
          address?: string | null
          latitude?: number | null
          longitude?: number | null
          planned_distance_km?: number | null
          event_type?: string
          image_path?: string | null
          capacity?: number | null
          visibility?: string
          organizer_id?: string | null
          status?: string
          cancel_reason?: string | null
          created_by?: string | null
          created_at?: string
          updated_at?: string
          reminder_sent_at?: string | null
        }
        Update: {
          id?: string
          title?: string
          description?: string | null
          instructions?: string | null
          starts_at?: string
          ends_at?: string | null
          location?: string
          address?: string | null
          latitude?: number | null
          longitude?: number | null
          planned_distance_km?: number | null
          event_type?: string
          image_path?: string | null
          capacity?: number | null
          visibility?: string
          organizer_id?: string | null
          status?: string
          cancel_reason?: string | null
          created_by?: string | null
          created_at?: string
          updated_at?: string
          reminder_sent_at?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "events_organizer_id_fkey"
            columns: ["organizer_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      gallery_albums: {
        Row: {
          id: string
          title: string
          description: string | null
          album_type: string
          event_id: string | null
          challenge_id: string | null
          album_date: string | null
          cover_path: string | null
          visibility: string
          created_by: string | null
          created_at: string
          updated_at: string
        }
        Insert: {
          id?: string
          title: string
          description?: string | null
          album_type?: string
          event_id?: string | null
          challenge_id?: string | null
          album_date?: string | null
          cover_path?: string | null
          visibility?: string
          created_by?: string | null
          created_at?: string
          updated_at?: string
        }
        Update: {
          id?: string
          title?: string
          description?: string | null
          album_type?: string
          event_id?: string | null
          challenge_id?: string | null
          album_date?: string | null
          cover_path?: string | null
          visibility?: string
          created_by?: string | null
          created_at?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "gallery_albums_challenge_id_fkey"
            columns: ["challenge_id"]
            isOneToOne: false
            referencedRelation: "challenges"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "gallery_albums_event_id_fkey"
            columns: ["event_id"]
            isOneToOne: false
            referencedRelation: "events"
            referencedColumns: ["id"]
          },
        ]
      }
      gallery_photos: {
        Row: {
          id: string
          album_id: string
          title: string | null
          description: string | null
          storage_path: string
          public_path: string | null
          taken_at: string | null
          visibility: string
          published: boolean
          consent_confirmed: boolean
          uploaded_by: string | null
          created_at: string
          updated_at: string
        }
        Insert: {
          id?: string
          album_id: string
          title?: string | null
          description?: string | null
          storage_path: string
          public_path?: string | null
          taken_at?: string | null
          visibility?: string
          published?: boolean
          consent_confirmed?: boolean
          uploaded_by?: string | null
          created_at?: string
          updated_at?: string
        }
        Update: {
          id?: string
          album_id?: string
          title?: string | null
          description?: string | null
          storage_path?: string
          public_path?: string | null
          taken_at?: string | null
          visibility?: string
          published?: boolean
          consent_confirmed?: boolean
          uploaded_by?: string | null
          created_at?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "gallery_photos_album_id_fkey"
            columns: ["album_id"]
            isOneToOne: false
            referencedRelation: "gallery_albums"
            referencedColumns: ["id"]
          },
        ]
      }
      member_achievements: {
        Row: {
          id: string
          member_id: string
          achievement_id: string
          unlocked_at: string
          revoked_at: string | null
          revoked_reason: string | null
          created_at: string
        }
        Insert: {
          id?: string
          member_id: string
          achievement_id: string
          unlocked_at?: string
          revoked_at?: string | null
          revoked_reason?: string | null
          created_at?: string
        }
        Update: {
          id?: string
          member_id?: string
          achievement_id?: string
          unlocked_at?: string
          revoked_at?: string | null
          revoked_reason?: string | null
          created_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "member_achievements_achievement_id_fkey"
            columns: ["achievement_id"]
            isOneToOne: false
            referencedRelation: "achievements"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "member_achievements_member_id_fkey"
            columns: ["member_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      member_permissions: {
        Row: {
          user_id: string
          permission: string
          granted_by: string | null
          granted_at: string
          created_at: string
        }
        Insert: {
          user_id: string
          permission: string
          granted_by?: string | null
          granted_at?: string
          created_at?: string
        }
        Update: {
          user_id?: string
          permission?: string
          granted_by?: string | null
          granted_at?: string
          created_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "member_permissions_granted_by_fkey"
            columns: ["granted_by"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "member_permissions_user_id_fkey"
            columns: ["user_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      membership_requests: {
        Row: {
          id: string
          user_id: string
          status: string
          message: string | null
          reviewed_by: string | null
          reviewed_at: string | null
          rejection_reason: string | null
          created_at: string
        }
        Insert: {
          id?: string
          user_id: string
          status?: string
          message?: string | null
          reviewed_by?: string | null
          reviewed_at?: string | null
          rejection_reason?: string | null
          created_at?: string
        }
        Update: {
          id?: string
          user_id?: string
          status?: string
          message?: string | null
          reviewed_by?: string | null
          reviewed_at?: string | null
          rejection_reason?: string | null
          created_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "membership_requests_reviewed_by_fkey"
            columns: ["reviewed_by"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "membership_requests_user_id_fkey"
            columns: ["user_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      notifications: {
        Row: {
          id: string
          user_id: string
          title: string
          message: string
          notification_type: string
          link: string | null
          read_at: string | null
          created_at: string
        }
        Insert: {
          id?: string
          user_id: string
          title: string
          message: string
          notification_type?: string
          link?: string | null
          read_at?: string | null
          created_at?: string
        }
        Update: {
          id?: string
          user_id?: string
          title?: string
          message?: string
          notification_type?: string
          link?: string | null
          read_at?: string | null
          created_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "notifications_user_id_fkey"
            columns: ["user_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      outbound_messages: {
        Row: {
          id: string
          channel: string
          recipient_user_id: string | null
          template: string
          payload: Json
          status: string
          error: string | null
          created_at: string
          processed_at: string | null
        }
        Insert: {
          id?: string
          channel?: string
          recipient_user_id?: string | null
          template: string
          payload?: Json
          status?: string
          error?: string | null
          created_at?: string
          processed_at?: string | null
        }
        Update: {
          id?: string
          channel?: string
          recipient_user_id?: string | null
          template?: string
          payload?: Json
          status?: string
          error?: string | null
          created_at?: string
          processed_at?: string | null
        }
        Relationships: [
          {
            foreignKeyName: "outbound_messages_recipient_user_id_fkey"
            columns: ["recipient_user_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      post_comments: {
        Row: {
          id: string
          post_id: string
          author_id: string | null
          content: string
          status: string
          created_at: string
          updated_at: string
        }
        Insert: {
          id?: string
          post_id: string
          author_id?: string | null
          content: string
          status?: string
          created_at?: string
          updated_at?: string
        }
        Update: {
          id?: string
          post_id?: string
          author_id?: string | null
          content?: string
          status?: string
          created_at?: string
          updated_at?: string
        }
        Relationships: [
          {
            foreignKeyName: "post_comments_author_id_fkey"
            columns: ["author_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
          {
            foreignKeyName: "post_comments_post_id_fkey"
            columns: ["post_id"]
            isOneToOne: false
            referencedRelation: "posts"
            referencedColumns: ["id"]
          },
        ]
      }
      posts: {
        Row: {
          id: string
          author_id: string | null
          title: string | null
          content: string
          image_path: string | null
          post_type: string
          visibility: string
          status: string
          moderation_reason: string | null
          created_at: string
          updated_at: string
          photo_consent_confirmed: boolean
        }
        Insert: {
          id?: string
          author_id?: string | null
          title?: string | null
          content: string
          image_path?: string | null
          post_type: string
          visibility?: string
          status?: string
          moderation_reason?: string | null
          created_at?: string
          updated_at?: string
          photo_consent_confirmed?: boolean
        }
        Update: {
          id?: string
          author_id?: string | null
          title?: string | null
          content?: string
          image_path?: string | null
          post_type?: string
          visibility?: string
          status?: string
          moderation_reason?: string | null
          created_at?: string
          updated_at?: string
          photo_consent_confirmed?: boolean
        }
        Relationships: [
          {
            foreignKeyName: "posts_author_id_fkey"
            columns: ["author_id"]
            isOneToOne: false
            referencedRelation: "profiles"
            referencedColumns: ["id"]
          },
        ]
      }
      profiles: {
        Row: {
          id: string
          full_name: string
          email: string | null
          phone: string | null
          city: string | null
          avatar_path: string | null
          bio: string | null
          role: string
          membership_status: string
          show_public_profile: boolean
          show_in_ranking: boolean
          photo_consent: boolean
          terms_accepted_at: string | null
          terms_version: string | null
          approved_at: string | null
          suspended_reason: string | null
          created_at: string
          updated_at: string
        }
        Insert: {
          id: string
          full_name: string
          email?: string | null
          phone?: string | null
          city?: string | null
          avatar_path?: string | null
          bio?: string | null
          role?: string
          membership_status?: string
          show_public_profile?: boolean
          show_in_ranking?: boolean
          photo_consent?: boolean
          terms_accepted_at?: string | null
          terms_version?: string | null
          approved_at?: string | null
          suspended_reason?: string | null
          created_at?: string
          updated_at?: string
        }
        Update: {
          id?: string
          full_name?: string
          email?: string | null
          phone?: string | null
          city?: string | null
          avatar_path?: string | null
          bio?: string | null
          role?: string
          membership_status?: string
          show_public_profile?: boolean
          show_in_ranking?: boolean
          photo_consent?: boolean
          terms_accepted_at?: string | null
          terms_version?: string | null
          approved_at?: string | null
          suspended_reason?: string | null
          created_at?: string
          updated_at?: string
        }
        Relationships: [
        ]
      }
    }
    Views: {
      [_ in never]: never
    }
    Functions: {
      accept_terms: { Args: never; Returns: undefined }
      admin_get_member: { Args: { p_user_id: string }; Returns: Json }
      admin_list_activities: { Args: { p_status?: string; p_search?: string; p_from?: string; p_to?: string; p_sort?: string; p_desc?: boolean; p_limit?: number; p_offset?: number }; Returns: { id: string | null; member_id: string | null; member_name: string | null; member_avatar_path: string | null; created_by_name: string | null; source: string | null; activity_date: string | null; distance_km: number | null; duration_seconds: number | null; pace_seconds_per_km: number | null; activity_type: string | null; event_id: string | null; notes: string | null; image_path: string | null; status: string | null; rejection_reason: string | null; reviewed_by_name: string | null; reviewed_at: string | null; created_at: string | null; revisions: number | null; total_count: number | null }[] }
      admin_list_members: { Args: { p_search?: string; p_status?: string; p_role?: string; p_sort?: string; p_desc?: boolean; p_limit?: number; p_offset?: number }; Returns: { id: string | null; full_name: string | null; email: string | null; phone: string | null; city: string | null; avatar_path: string | null; role: string | null; membership_status: string | null; approved_at: string | null; suspended_reason: string | null; created_at: string | null; total_count: number | null }[] }
      admin_list_membership_requests: { Args: { p_status?: string; p_search?: string; p_limit?: number; p_offset?: number }; Returns: { request_id: string | null; user_id: string | null; full_name: string | null; email: string | null; phone: string | null; city: string | null; bio: string | null; avatar_path: string | null; message: string | null; status: string | null; rejection_reason: string | null; reviewed_by_name: string | null; reviewed_at: string | null; created_at: string | null; membership_status: string | null; total_count: number | null }[] }
      admin_list_staff: { Args: never; Returns: { id: string | null; full_name: string | null; email: string | null; avatar_path: string | null; role: string | null; membership_status: string | null; permissions: string[] | null }[] }
      app_timezone: { Args: never; Returns: string }
      app_today: { Args: never; Returns: string }
      approve_member: { Args: { p_user_id: string }; Returns: undefined }
      audit_filter_options: { Args: never; Returns: Json }
      bulk_review_activities: { Args: { p_activity_ids: string[]; p_approve: boolean; p_reason?: string }; Returns: number }
      can_write_public_media: { Args: { p_name: string }; Returns: boolean }
      cancel_attendance: { Args: { p_event_id: string }; Returns: undefined }
      confirm_attendance: { Args: { p_event_id: string }; Returns: Json }
      correct_activity: { Args: { p_activity_id: string; p_reason: string; p_activity_date?: string; p_distance_km?: number; p_duration_seconds?: number; p_activity_type?: string; p_notes?: string }; Returns: undefined }
      create_activity: { Args: { p_client_request_id: string; p_activity_date: string; p_distance_km: number; p_duration_seconds: number; p_activity_type: string; p_member_id?: string; p_event_id?: string; p_notes?: string; p_image_path?: string; p_confirm_duplicate?: boolean; p_approve?: boolean }; Returns: Json }
      current_app_role: { Args: never; Returns: string }
      export_my_data: { Args: never; Returns: Json }
      finish_challenge: { Args: { p_id: string }; Returns: number }
      get_activity_revisions: { Args: { p_activity_id: string }; Returns: { id: string | null; previous_values: Json | null; new_values: Json | null; reason: string | null; changed_by_name: string | null; changed_at: string | null }[] }
      get_admin_dashboard: { Args: never; Returns: Json }
      get_challenge_progress: { Args: { p_id: string }; Returns: Json }
      get_event_attendees: { Args: { p_event_id: string }; Returns: { id: string | null; full_name: string | null; avatar_path: string | null }[] }
      get_event_roster: { Args: { p_event_id: string; p_search?: string }; Returns: { member_id: string | null; full_name: string | null; avatar_path: string | null; confirmation_status: string | null; attendance_status: string | null; in_roster: boolean | null }[] }
      get_feature_flags: { Args: never; Returns: Json }
      get_member_dashboard: { Args: never; Returns: Json }
      get_my_achievements: { Args: never; Returns: { id: string | null; title: string | null; description: string | null; achievement_type: string | null; threshold: number | null; current_value: number | null; unlocked_at: string | null }[] }
      get_my_permissions: { Args: never; Returns: string[] }
      get_my_profile: { Args: never; Returns: Database["public"]["Tables"]["profiles"]["Row"][] }
      get_public_achievements: { Args: never; Returns: { id: string | null; title: string | null; description: string | null; achievement_type: string | null; threshold: number | null; holders: number | null }[] }
      get_public_events: { Args: { p_scope?: string; p_limit?: number }; Returns: { id: string | null; title: string | null; description: string | null; starts_at: string | null; ends_at: string | null; location: string | null; address: string | null; planned_distance_km: number | null; event_type: string | null; status: string | null }[] }
      get_public_gallery: { Args: { p_limit?: number }; Returns: { id: string | null; title: string | null; public_path: string | null; album_title: string | null; album_id: string | null }[] }
      get_public_members: { Args: { p_limit?: number }; Returns: { full_name: string | null; avatar_path: string | null; joined_year: number | null }[] }
      get_public_overview: { Args: never; Returns: Json }
      get_public_ranking: { Args: { p_period?: string }; Returns: { rank_position: number | null; full_name: string | null; metric_value: number | null }[] }
      get_public_settings: { Args: never; Returns: Json }
      get_ranking: { Args: { p_category?: string; p_period?: string; p_year?: number; p_month?: number }; Returns: { rank_position: number | null; user_id: string | null; full_name: string | null; avatar_path: string | null; metric_value: number | null; is_me: boolean | null; hidden_self: boolean | null }[] }
      grant_permission: { Args: { p_user_id: string; p_permission: string }; Returns: undefined }
      has_permission: { Args: { p_permission: string }; Returns: boolean }
      has_role: { Args: { p_min_role: string }; Returns: boolean }
      is_approved: { Args: never; Returns: boolean }
      is_client_request: { Args: never; Returns: boolean }
      is_public_profile: { Args: { p_user_id: string }; Returns: boolean }
      list_achievement_holders: { Args: { p_achievement_id: string }; Returns: { member_id: string | null; full_name: string | null; avatar_path: string | null; unlocked_at: string | null; revoked_at: string | null; revoked_reason: string | null }[] }
      list_audit_logs: { Args: { p_actor?: string; p_action?: string; p_entity_type?: string; p_from?: string; p_to?: string; p_limit?: number; p_offset?: number }; Returns: { id: string | null; actor_id: string | null; actor_name: string | null; action: string | null; entity_type: string | null; entity_id: string | null; entity_name: string | null; details: Json | null; created_at: string | null; total_count: number | null }[] }
      list_challenges: { Args: { p_status?: string }; Returns: { id: string | null; title: string | null; description: string | null; goal_type: string | null; goal_value: number | null; start_date: string | null; end_date: string | null; requires_enrollment: boolean | null; status: string | null; participants_count: number | null; progress: number | null; percent: number | null; days_left: number | null; joined: boolean | null }[] }
      list_comments: { Args: { p_post_id: string }; Returns: { id: string | null; author_id: string | null; author_name: string | null; author_avatar: string | null; content: string | null; status: string | null; created_at: string | null; mine: boolean | null }[] }
      list_deletion_requests: { Args: { p_status?: string }; Returns: { id: string | null; user_id: string | null; full_name: string | null; member_role: string | null; reason: string | null; status: string | null; created_at: string | null }[] }
      list_events: { Args: { p_scope?: string; p_limit?: number; p_offset?: number }; Returns: { id: string | null; title: string | null; description: string | null; instructions: string | null; starts_at: string | null; ends_at: string | null; location: string | null; address: string | null; latitude: number | null; longitude: number | null; planned_distance_km: number | null; event_type: string | null; capacity: number | null; visibility: string | null; organizer_name: string | null; status: string | null; cancel_reason: string | null; confirmed_count: number | null; my_confirmation: string | null; my_attendance: string | null; total_count: number | null }[] }
      list_posts: { Args: { p_type?: string; p_scope?: string; p_limit?: number; p_offset?: number }; Returns: { id: string | null; author_id: string | null; author_name: string | null; author_avatar: string | null; title: string | null; content: string | null; image_path: string | null; post_type: string | null; visibility: string | null; status: string | null; moderation_reason: string | null; created_at: string | null; comments_count: number | null; open_reports: number | null; total_count: number | null }[] }
      list_reports: { Args: { p_status?: string }; Returns: { id: string | null; post_id: string | null; comment_id: string | null; target_type: string | null; excerpt: string | null; target_status: string | null; reporter_name: string | null; reason: string | null; status: string | null; created_at: string | null }[] }
      mark_attendance: { Args: { p_event_id: string; p_member_id: string; p_status: string }; Returns: undefined }
      mark_confirmed_present: { Args: { p_event_id: string }; Returns: number }
      moderate_comment: { Args: { p_id: string; p_status: string; p_reason?: string }; Returns: undefined }
      moderate_post: { Args: { p_id: string; p_status: string; p_reason?: string }; Returns: undefined }
      permission_list: { Args: never; Returns: string[] }
      process_deletion_request: { Args: { p_id: string; p_action: string; p_note?: string }; Returns: undefined }
      reactivate_member: { Args: { p_user_id: string }; Returns: undefined }
      reapply_membership: { Args: { p_message?: string }; Returns: undefined }
      reject_member: { Args: { p_user_id: string; p_reason: string }; Returns: undefined }
      report_content: { Args: { p_post_id?: string; p_comment_id?: string; p_reason?: string }; Returns: undefined }
      request_account_deletion: { Args: { p_reason?: string }; Returns: undefined }
      resolve_report: { Args: { p_id: string }; Returns: undefined }
      review_activity: { Args: { p_activity_id: string; p_approve: boolean; p_reason?: string }; Returns: undefined }
      revoke_achievement: { Args: { p_member_id: string; p_achievement_id: string; p_reason: string }; Returns: undefined }
      revoke_permission: { Args: { p_user_id: string; p_permission: string }; Returns: undefined }
      role_rank: { Args: { p_role: string }; Returns: number }
      search_members_for_activity: { Args: { p_search?: string }; Returns: { id: string | null; full_name: string | null; avatar_path: string | null }[] }
      set_community_features: { Args: { p_member_posts: boolean; p_comments: boolean }; Returns: undefined }
      set_member_role: { Args: { p_user_id: string; p_role: string }; Returns: undefined }
      storage_owner_segment: { Args: { p_name: string; p_position?: number }; Returns: string }
      suspend_member: { Args: { p_user_id: string; p_reason: string }; Returns: undefined }
      transfer_ownership: { Args: { p_new_owner: string; p_confirmation: string }; Returns: undefined }
      update_settings: { Args: { p_values: Json }; Returns: undefined }
    }
    Enums: {
      [_ in never]: never
    }
    CompositeTypes: {
      [_ in never]: never
    }
  }
}

type PublicSchema = Database["public"]

export type Tables<T extends keyof PublicSchema["Tables"]> = PublicSchema["Tables"][T]["Row"]
export type TablesInsert<T extends keyof PublicSchema["Tables"]> = PublicSchema["Tables"][T]["Insert"]
export type TablesUpdate<T extends keyof PublicSchema["Tables"]> = PublicSchema["Tables"][T]["Update"]
export type Functions<T extends keyof PublicSchema["Functions"]> = PublicSchema["Functions"][T]

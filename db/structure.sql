SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET transaction_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- Name: vector; Type: EXTENSION; Schema: -; Owner: -
--

CREATE EXTENSION IF NOT EXISTS vector WITH SCHEMA public;


--
-- Name: next_domain_event_version(text, bigint); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.next_domain_event_version(p_aggregate_type text, p_aggregate_id bigint) RETURNS bigint
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
BEGIN
  PERFORM pg_advisory_xact_lock(
    hashtextextended(p_aggregate_type || ':' || p_aggregate_id::text, 0)
  );
  RETURN COALESCE(
    (SELECT max(version) FROM domain_events
      WHERE aggregate_type = p_aggregate_type AND aggregate_id = p_aggregate_id),
    0
  ) + 1;
END
$$;


SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: active_storage_attachments; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.active_storage_attachments (
    id bigint NOT NULL,
    name character varying NOT NULL,
    record_type character varying NOT NULL,
    record_id bigint NOT NULL,
    blob_id bigint NOT NULL,
    created_at timestamp(6) without time zone NOT NULL
);


--
-- Name: active_storage_attachments_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.active_storage_attachments_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: active_storage_attachments_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.active_storage_attachments_id_seq OWNED BY public.active_storage_attachments.id;


--
-- Name: active_storage_blobs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.active_storage_blobs (
    id bigint NOT NULL,
    key character varying NOT NULL,
    filename character varying NOT NULL,
    content_type character varying,
    metadata text,
    service_name character varying NOT NULL,
    byte_size bigint NOT NULL,
    checksum character varying,
    created_at timestamp(6) without time zone NOT NULL
);


--
-- Name: active_storage_blobs_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.active_storage_blobs_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: active_storage_blobs_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.active_storage_blobs_id_seq OWNED BY public.active_storage_blobs.id;


--
-- Name: active_storage_variant_records; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.active_storage_variant_records (
    id bigint NOT NULL,
    blob_id bigint NOT NULL,
    variation_digest character varying NOT NULL
);


--
-- Name: active_storage_variant_records_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.active_storage_variant_records_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: active_storage_variant_records_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.active_storage_variant_records_id_seq OWNED BY public.active_storage_variant_records.id;


--
-- Name: ar_internal_metadata; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.ar_internal_metadata (
    key character varying NOT NULL,
    value character varying,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


--
-- Name: branches; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.branches (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    name character varying NOT NULL,
    slug character varying NOT NULL,
    code character varying,
    is_headquarters boolean DEFAULT false NOT NULL,
    whatsapp_phone character varying,
    instagram_handle character varying,
    active boolean DEFAULT true NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    ig_user_id character varying,
    whatsapp_phone_number_id character varying,
    whatsapp_access_token text,
    whatsapp_webhook_secret text,
    instagram_access_token text,
    instagram_app_secret text,
    instagram_webhook_verify_token text
);

ALTER TABLE ONLY public.branches FORCE ROW LEVEL SECURITY;


--
-- Name: branches_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.branches_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: branches_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.branches_id_seq OWNED BY public.branches.id;


--
-- Name: conversations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.conversations (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    branch_id bigint NOT NULL,
    product_id bigint,
    product_variant_id bigint,
    channel character varying DEFAULT 'whatsapp'::character varying NOT NULL,
    status character varying DEFAULT 'open'::character varying NOT NULL,
    external_thread_id character varying NOT NULL,
    contact_external_id character varying NOT NULL,
    contact_name character varying,
    ig_media_id character varying,
    last_message_at timestamp(6) without time zone,
    last_message_preview character varying,
    unread_count integer DEFAULT 0 NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT conversations_channel_valid CHECK (((channel)::text = ANY (ARRAY[('instagram'::character varying)::text, ('whatsapp'::character varying)::text]))),
    CONSTRAINT conversations_status_valid CHECK (((status)::text = ANY (ARRAY[('open'::character varying)::text, ('pending'::character varying)::text, ('handoff_requested'::character varying)::text, ('closed'::character varying)::text])))
);

ALTER TABLE ONLY public.conversations FORCE ROW LEVEL SECURITY;


--
-- Name: conversations_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.conversations_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: conversations_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.conversations_id_seq OWNED BY public.conversations.id;


--
-- Name: domain_events; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.domain_events (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    tenant_id bigint NOT NULL,
    aggregate_type character varying NOT NULL,
    aggregate_id bigint NOT NULL,
    event_type character varying NOT NULL,
    payload jsonb DEFAULT '{}'::jsonb NOT NULL,
    metadata jsonb DEFAULT '{}'::jsonb NOT NULL,
    occurred_at timestamp(6) without time zone NOT NULL,
    version bigint NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);

ALTER TABLE ONLY public.domain_events FORCE ROW LEVEL SECURITY;


--
-- Name: kafka_processed_events; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.kafka_processed_events (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    event_id uuid NOT NULL,
    topic character varying NOT NULL,
    consumer_group character varying NOT NULL,
    processed_at timestamp(6) without time zone NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


--
-- Name: membership_branches; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.membership_branches (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    membership_id bigint NOT NULL,
    branch_id bigint NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);

ALTER TABLE ONLY public.membership_branches FORCE ROW LEVEL SECURITY;


--
-- Name: membership_branches_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.membership_branches_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: membership_branches_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.membership_branches_id_seq OWNED BY public.membership_branches.id;


--
-- Name: memberships; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.memberships (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    user_id bigint NOT NULL,
    role_id bigint NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);

ALTER TABLE ONLY public.memberships FORCE ROW LEVEL SECURITY;


--
-- Name: memberships_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.memberships_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: memberships_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.memberships_id_seq OWNED BY public.memberships.id;


--
-- Name: messages; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.messages (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    branch_id bigint NOT NULL,
    conversation_id bigint NOT NULL,
    direction character varying NOT NULL,
    status character varying DEFAULT 'received'::character varying NOT NULL,
    body text NOT NULL,
    external_message_id character varying,
    sender_name character varying,
    metadata jsonb DEFAULT '{}'::jsonb NOT NULL,
    sent_at timestamp(6) without time zone,
    received_at timestamp(6) without time zone,
    error_message text,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT messages_direction_valid CHECK (((direction)::text = ANY (ARRAY[('inbound'::character varying)::text, ('outbound'::character varying)::text]))),
    CONSTRAINT messages_status_valid CHECK (((status)::text = ANY (ARRAY[('received'::character varying)::text, ('queued'::character varying)::text, ('sent'::character varying)::text, ('failed'::character varying)::text])))
);

ALTER TABLE ONLY public.messages FORCE ROW LEVEL SECURITY;


--
-- Name: messages_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.messages_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: messages_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.messages_id_seq OWNED BY public.messages.id;


--
-- Name: outbox_messages; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.outbox_messages (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    domain_event_id uuid NOT NULL,
    tenant_id bigint NOT NULL,
    topic character varying NOT NULL,
    event_type character varying NOT NULL,
    payload jsonb DEFAULT '{}'::jsonb NOT NULL,
    status character varying DEFAULT 'pending'::character varying NOT NULL,
    published_at timestamp(6) without time zone,
    last_error text,
    publishing_claimed_at timestamp(6) without time zone,
    kafka_sent_at timestamp(6) without time zone,
    permanent_failure boolean DEFAULT false NOT NULL,
    publish_attempts integer DEFAULT 0 NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);

ALTER TABLE ONLY public.outbox_messages FORCE ROW LEVEL SECURITY;


--
-- Name: permission_actions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.permission_actions (
    id bigint NOT NULL,
    permission_id bigint NOT NULL,
    action character varying NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


--
-- Name: permission_actions_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.permission_actions_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: permission_actions_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.permission_actions_id_seq OWNED BY public.permission_actions.id;


--
-- Name: permissions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.permissions (
    id bigint NOT NULL,
    key character varying NOT NULL,
    resource character varying NOT NULL,
    description character varying,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


--
-- Name: permissions_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.permissions_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: permissions_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.permissions_id_seq OWNED BY public.permissions.id;


--
-- Name: platform_events; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.platform_events (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    aggregate_type character varying NOT NULL,
    aggregate_id bigint NOT NULL,
    event_type character varying NOT NULL,
    payload jsonb DEFAULT '{}'::jsonb NOT NULL,
    metadata jsonb DEFAULT '{}'::jsonb NOT NULL,
    occurred_at timestamp(6) without time zone NOT NULL,
    version bigint NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


--
-- Name: platform_outbox_messages; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.platform_outbox_messages (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    platform_event_id uuid NOT NULL,
    topic character varying NOT NULL,
    event_type character varying NOT NULL,
    payload jsonb DEFAULT '{}'::jsonb NOT NULL,
    status character varying DEFAULT 'pending'::character varying NOT NULL,
    published_at timestamp(6) without time zone,
    last_error text,
    publishing_claimed_at timestamp(6) without time zone,
    kafka_sent_at timestamp(6) without time zone,
    permanent_failure boolean DEFAULT false NOT NULL,
    publish_attempts integer DEFAULT 0 NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


--
-- Name: product_variants; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.product_variants (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    product_id bigint NOT NULL,
    branch_id bigint NOT NULL,
    sku character varying NOT NULL,
    color character varying,
    size character varying,
    price_cents integer NOT NULL,
    stock_total integer DEFAULT 0 NOT NULL,
    stock_reserved integer DEFAULT 0 NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT product_variants_price_cents_non_negative CHECK ((price_cents >= 0)),
    CONSTRAINT product_variants_stock_reserved_non_negative CHECK ((stock_reserved >= 0)),
    CONSTRAINT product_variants_stock_reserved_within_total CHECK ((stock_reserved <= stock_total)),
    CONSTRAINT product_variants_stock_total_non_negative CHECK ((stock_total >= 0))
);

ALTER TABLE ONLY public.product_variants FORCE ROW LEVEL SECURITY;


--
-- Name: product_variants_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.product_variants_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: product_variants_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.product_variants_id_seq OWNED BY public.product_variants.id;


--
-- Name: products; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.products (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    name character varying NOT NULL,
    slug character varying NOT NULL,
    description text,
    category character varying,
    tags text[] DEFAULT '{}'::text[] NOT NULL,
    active boolean DEFAULT true NOT NULL,
    embedding public.vector(768),
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);

ALTER TABLE ONLY public.products FORCE ROW LEVEL SECURITY;


--
-- Name: products_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.products_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: products_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.products_id_seq OWNED BY public.products.id;


--
-- Name: role_permissions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.role_permissions (
    id bigint NOT NULL,
    role_id bigint NOT NULL,
    permission_action_id bigint NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);

ALTER TABLE ONLY public.role_permissions FORCE ROW LEVEL SECURITY;


--
-- Name: role_permissions_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.role_permissions_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: role_permissions_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.role_permissions_id_seq OWNED BY public.role_permissions.id;


--
-- Name: roles; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.roles (
    id bigint NOT NULL,
    tenant_id bigint,
    name character varying NOT NULL,
    key character varying NOT NULL,
    description character varying,
    scope_type character varying DEFAULT 'tenant'::character varying NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT roles_scope_type_valid CHECK (((scope_type)::text = ANY (ARRAY[('tenant'::character varying)::text, ('branch'::character varying)::text])))
);

ALTER TABLE ONLY public.roles FORCE ROW LEVEL SECURITY;


--
-- Name: roles_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.roles_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: roles_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.roles_id_seq OWNED BY public.roles.id;


--
-- Name: schema_migrations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.schema_migrations (
    version character varying NOT NULL
);


--
-- Name: social_posts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.social_posts (
    id bigint NOT NULL,
    tenant_id bigint NOT NULL,
    product_id bigint NOT NULL,
    branch_id bigint NOT NULL,
    ig_media_id character varying,
    ig_container_id character varying,
    media_type character varying DEFAULT 'image'::character varying NOT NULL,
    status character varying DEFAULT 'draft'::character varying NOT NULL,
    caption text,
    permalink character varying,
    error_message text,
    published_at timestamp(6) without time zone,
    highlight_pinned_at timestamp(6) without time zone,
    highlight_category character varying,
    photo_attachment_ids bigint[] DEFAULT '{}'::bigint[] NOT NULL,
    video_url character varying,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT social_posts_media_type_valid CHECK (((media_type)::text = ANY (ARRAY[('image'::character varying)::text, ('carousel'::character varying)::text, ('reels'::character varying)::text, ('stories'::character varying)::text]))),
    CONSTRAINT social_posts_status_valid CHECK (((status)::text = ANY (ARRAY[('draft'::character varying)::text, ('creating_container'::character varying)::text, ('processing'::character varying)::text, ('published'::character varying)::text, ('failed'::character varying)::text])))
);

ALTER TABLE ONLY public.social_posts FORCE ROW LEVEL SECURITY;


--
-- Name: social_posts_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.social_posts_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: social_posts_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.social_posts_id_seq OWNED BY public.social_posts.id;


--
-- Name: tenants; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.tenants (
    id bigint NOT NULL,
    name character varying NOT NULL,
    slug character varying NOT NULL,
    whatsapp_driver character varying DEFAULT 'wuzapi'::character varying NOT NULL,
    instagram_access_token text,
    instagram_app_secret text,
    instagram_webhook_verify_token text,
    whatsapp_access_token text,
    whatsapp_webhook_secret text,
    payment_api_key text,
    payment_webhook_secret text,
    whatsapp_phone character varying,
    instagram_handle character varying,
    bio text,
    ig_user_id character varying,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    whatsapp_phone_number_id character varying,
    whatsapp_business_account_id character varying
);


--
-- Name: tenants_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.tenants_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: tenants_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.tenants_id_seq OWNED BY public.tenants.id;


--
-- Name: users; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.users (
    id bigint NOT NULL,
    email character varying NOT NULL,
    name character varying NOT NULL,
    password_digest character varying NOT NULL,
    admin boolean DEFAULT false NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


--
-- Name: users_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.users_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: users_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.users_id_seq OWNED BY public.users.id;


--
-- Name: active_storage_attachments id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.active_storage_attachments ALTER COLUMN id SET DEFAULT nextval('public.active_storage_attachments_id_seq'::regclass);


--
-- Name: active_storage_blobs id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.active_storage_blobs ALTER COLUMN id SET DEFAULT nextval('public.active_storage_blobs_id_seq'::regclass);


--
-- Name: active_storage_variant_records id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.active_storage_variant_records ALTER COLUMN id SET DEFAULT nextval('public.active_storage_variant_records_id_seq'::regclass);


--
-- Name: branches id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.branches ALTER COLUMN id SET DEFAULT nextval('public.branches_id_seq'::regclass);


--
-- Name: conversations id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.conversations ALTER COLUMN id SET DEFAULT nextval('public.conversations_id_seq'::regclass);


--
-- Name: membership_branches id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.membership_branches ALTER COLUMN id SET DEFAULT nextval('public.membership_branches_id_seq'::regclass);


--
-- Name: memberships id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.memberships ALTER COLUMN id SET DEFAULT nextval('public.memberships_id_seq'::regclass);


--
-- Name: messages id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.messages ALTER COLUMN id SET DEFAULT nextval('public.messages_id_seq'::regclass);


--
-- Name: permission_actions id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.permission_actions ALTER COLUMN id SET DEFAULT nextval('public.permission_actions_id_seq'::regclass);


--
-- Name: permissions id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.permissions ALTER COLUMN id SET DEFAULT nextval('public.permissions_id_seq'::regclass);


--
-- Name: product_variants id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.product_variants ALTER COLUMN id SET DEFAULT nextval('public.product_variants_id_seq'::regclass);


--
-- Name: products id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.products ALTER COLUMN id SET DEFAULT nextval('public.products_id_seq'::regclass);


--
-- Name: role_permissions id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.role_permissions ALTER COLUMN id SET DEFAULT nextval('public.role_permissions_id_seq'::regclass);


--
-- Name: roles id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.roles ALTER COLUMN id SET DEFAULT nextval('public.roles_id_seq'::regclass);


--
-- Name: social_posts id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.social_posts ALTER COLUMN id SET DEFAULT nextval('public.social_posts_id_seq'::regclass);


--
-- Name: tenants id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tenants ALTER COLUMN id SET DEFAULT nextval('public.tenants_id_seq'::regclass);


--
-- Name: users id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users ALTER COLUMN id SET DEFAULT nextval('public.users_id_seq'::regclass);


--
-- Name: active_storage_attachments active_storage_attachments_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.active_storage_attachments
    ADD CONSTRAINT active_storage_attachments_pkey PRIMARY KEY (id);


--
-- Name: active_storage_blobs active_storage_blobs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.active_storage_blobs
    ADD CONSTRAINT active_storage_blobs_pkey PRIMARY KEY (id);


--
-- Name: active_storage_variant_records active_storage_variant_records_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.active_storage_variant_records
    ADD CONSTRAINT active_storage_variant_records_pkey PRIMARY KEY (id);


--
-- Name: ar_internal_metadata ar_internal_metadata_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ar_internal_metadata
    ADD CONSTRAINT ar_internal_metadata_pkey PRIMARY KEY (key);


--
-- Name: branches branches_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.branches
    ADD CONSTRAINT branches_pkey PRIMARY KEY (id);


--
-- Name: conversations conversations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.conversations
    ADD CONSTRAINT conversations_pkey PRIMARY KEY (id);


--
-- Name: domain_events domain_events_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.domain_events
    ADD CONSTRAINT domain_events_pkey PRIMARY KEY (id);


--
-- Name: kafka_processed_events kafka_processed_events_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.kafka_processed_events
    ADD CONSTRAINT kafka_processed_events_pkey PRIMARY KEY (id);


--
-- Name: membership_branches membership_branches_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.membership_branches
    ADD CONSTRAINT membership_branches_pkey PRIMARY KEY (id);


--
-- Name: memberships memberships_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.memberships
    ADD CONSTRAINT memberships_pkey PRIMARY KEY (id);


--
-- Name: messages messages_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.messages
    ADD CONSTRAINT messages_pkey PRIMARY KEY (id);


--
-- Name: outbox_messages outbox_messages_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.outbox_messages
    ADD CONSTRAINT outbox_messages_pkey PRIMARY KEY (id);


--
-- Name: permission_actions permission_actions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.permission_actions
    ADD CONSTRAINT permission_actions_pkey PRIMARY KEY (id);


--
-- Name: permissions permissions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.permissions
    ADD CONSTRAINT permissions_pkey PRIMARY KEY (id);


--
-- Name: platform_events platform_events_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.platform_events
    ADD CONSTRAINT platform_events_pkey PRIMARY KEY (id);


--
-- Name: platform_outbox_messages platform_outbox_messages_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.platform_outbox_messages
    ADD CONSTRAINT platform_outbox_messages_pkey PRIMARY KEY (id);


--
-- Name: product_variants product_variants_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.product_variants
    ADD CONSTRAINT product_variants_pkey PRIMARY KEY (id);


--
-- Name: products products_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.products
    ADD CONSTRAINT products_pkey PRIMARY KEY (id);


--
-- Name: role_permissions role_permissions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.role_permissions
    ADD CONSTRAINT role_permissions_pkey PRIMARY KEY (id);


--
-- Name: roles roles_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.roles
    ADD CONSTRAINT roles_pkey PRIMARY KEY (id);


--
-- Name: schema_migrations schema_migrations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.schema_migrations
    ADD CONSTRAINT schema_migrations_pkey PRIMARY KEY (version);


--
-- Name: social_posts social_posts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.social_posts
    ADD CONSTRAINT social_posts_pkey PRIMARY KEY (id);


--
-- Name: tenants tenants_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tenants
    ADD CONSTRAINT tenants_pkey PRIMARY KEY (id);


--
-- Name: users users_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT users_pkey PRIMARY KEY (id);


--
-- Name: idx_on_tenant_id_branch_id_last_message_at_9e5b2f19c2; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_on_tenant_id_branch_id_last_message_at_9e5b2f19c2 ON public.conversations USING btree (tenant_id, branch_id, last_message_at);


--
-- Name: index_active_storage_attachments_on_blob_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_active_storage_attachments_on_blob_id ON public.active_storage_attachments USING btree (blob_id);


--
-- Name: index_active_storage_attachments_uniqueness; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_active_storage_attachments_uniqueness ON public.active_storage_attachments USING btree (record_type, record_id, name, blob_id);


--
-- Name: index_active_storage_blobs_on_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_active_storage_blobs_on_key ON public.active_storage_blobs USING btree (key);


--
-- Name: index_active_storage_variant_records_uniqueness; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_active_storage_variant_records_uniqueness ON public.active_storage_variant_records USING btree (blob_id, variation_digest);


--
-- Name: index_branches_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_branches_on_tenant_id ON public.branches USING btree (tenant_id);


--
-- Name: index_branches_on_tenant_id_and_active; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_branches_on_tenant_id_and_active ON public.branches USING btree (tenant_id, active);


--
-- Name: index_branches_on_tenant_id_and_code; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_branches_on_tenant_id_and_code ON public.branches USING btree (tenant_id, code) WHERE (code IS NOT NULL);


--
-- Name: index_branches_on_tenant_id_and_ig_user_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_branches_on_tenant_id_and_ig_user_id ON public.branches USING btree (tenant_id, ig_user_id) WHERE (ig_user_id IS NOT NULL);


--
-- Name: index_branches_on_tenant_id_and_slug; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_branches_on_tenant_id_and_slug ON public.branches USING btree (tenant_id, slug);


--
-- Name: index_branches_on_tenant_id_and_whatsapp_phone_number_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_branches_on_tenant_id_and_whatsapp_phone_number_id ON public.branches USING btree (tenant_id, whatsapp_phone_number_id) WHERE (whatsapp_phone_number_id IS NOT NULL);


--
-- Name: index_branches_on_tenant_single_headquarters; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_branches_on_tenant_single_headquarters ON public.branches USING btree (tenant_id, is_headquarters) WHERE (is_headquarters = true);


--
-- Name: index_conversations_on_branch_channel_thread; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_conversations_on_branch_channel_thread ON public.conversations USING btree (tenant_id, branch_id, channel, external_thread_id);


--
-- Name: index_conversations_on_branch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_conversations_on_branch_id ON public.conversations USING btree (branch_id);


--
-- Name: index_conversations_on_product_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_conversations_on_product_id ON public.conversations USING btree (product_id);


--
-- Name: index_conversations_on_product_variant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_conversations_on_product_variant_id ON public.conversations USING btree (product_variant_id);


--
-- Name: index_conversations_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_conversations_on_tenant_id ON public.conversations USING btree (tenant_id);


--
-- Name: index_conversations_on_tenant_id_and_branch_id_and_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_conversations_on_tenant_id_and_branch_id_and_status ON public.conversations USING btree (tenant_id, branch_id, status);


--
-- Name: index_conversations_on_tenant_id_and_product_variant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_conversations_on_tenant_id_and_product_variant_id ON public.conversations USING btree (tenant_id, product_variant_id);


--
-- Name: index_domain_events_on_aggregate_version; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_domain_events_on_aggregate_version ON public.domain_events USING btree (aggregate_type, aggregate_id, version);


--
-- Name: index_domain_events_on_event_type; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_domain_events_on_event_type ON public.domain_events USING btree (event_type);


--
-- Name: index_domain_events_on_occurred_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_domain_events_on_occurred_at ON public.domain_events USING btree (occurred_at);


--
-- Name: index_domain_events_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_domain_events_on_tenant_id ON public.domain_events USING btree (tenant_id);


--
-- Name: index_kafka_processed_events_on_idempotency; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_kafka_processed_events_on_idempotency ON public.kafka_processed_events USING btree (event_id, topic, consumer_group);


--
-- Name: index_membership_branches_on_branch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_membership_branches_on_branch_id ON public.membership_branches USING btree (branch_id);


--
-- Name: index_membership_branches_on_membership_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_membership_branches_on_membership_id ON public.membership_branches USING btree (membership_id);


--
-- Name: index_membership_branches_on_membership_id_and_branch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_membership_branches_on_membership_id_and_branch_id ON public.membership_branches USING btree (membership_id, branch_id);


--
-- Name: index_membership_branches_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_membership_branches_on_tenant_id ON public.membership_branches USING btree (tenant_id);


--
-- Name: index_membership_branches_on_tenant_id_and_branch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_membership_branches_on_tenant_id_and_branch_id ON public.membership_branches USING btree (tenant_id, branch_id);


--
-- Name: index_memberships_on_role_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_memberships_on_role_id ON public.memberships USING btree (role_id);


--
-- Name: index_memberships_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_memberships_on_tenant_id ON public.memberships USING btree (tenant_id);


--
-- Name: index_memberships_on_tenant_id_and_user_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_memberships_on_tenant_id_and_user_id ON public.memberships USING btree (tenant_id, user_id);


--
-- Name: index_memberships_on_user_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_memberships_on_user_id ON public.memberships USING btree (user_id);


--
-- Name: index_messages_on_branch_external_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_messages_on_branch_external_id ON public.messages USING btree (tenant_id, branch_id, external_message_id) WHERE (external_message_id IS NOT NULL);


--
-- Name: index_messages_on_branch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_messages_on_branch_id ON public.messages USING btree (branch_id);


--
-- Name: index_messages_on_conversation_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_messages_on_conversation_id ON public.messages USING btree (conversation_id);


--
-- Name: index_messages_on_conversation_id_and_created_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_messages_on_conversation_id_and_created_at ON public.messages USING btree (conversation_id, created_at);


--
-- Name: index_messages_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_messages_on_tenant_id ON public.messages USING btree (tenant_id);


--
-- Name: index_messages_on_tenant_id_and_branch_id_and_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_messages_on_tenant_id_and_branch_id_and_status ON public.messages USING btree (tenant_id, branch_id, status);


--
-- Name: index_outbox_messages_on_domain_event_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_outbox_messages_on_domain_event_id ON public.outbox_messages USING btree (domain_event_id);


--
-- Name: index_outbox_messages_on_publishing_claimed_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_outbox_messages_on_publishing_claimed_at ON public.outbox_messages USING btree (publishing_claimed_at) WHERE ((status)::text = 'publishing'::text);


--
-- Name: index_outbox_messages_on_retryable_failed; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_outbox_messages_on_retryable_failed ON public.outbox_messages USING btree (status, permanent_failure, updated_at) WHERE (((status)::text = 'failed'::text) AND (permanent_failure = false));


--
-- Name: index_outbox_messages_on_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_outbox_messages_on_status ON public.outbox_messages USING btree (status);


--
-- Name: index_outbox_messages_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_outbox_messages_on_tenant_id ON public.outbox_messages USING btree (tenant_id);


--
-- Name: index_permission_actions_on_permission_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_permission_actions_on_permission_id ON public.permission_actions USING btree (permission_id);


--
-- Name: index_permission_actions_on_permission_id_and_action; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_permission_actions_on_permission_id_and_action ON public.permission_actions USING btree (permission_id, action);


--
-- Name: index_permissions_on_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_permissions_on_key ON public.permissions USING btree (key);


--
-- Name: index_platform_events_on_aggregate_version; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_platform_events_on_aggregate_version ON public.platform_events USING btree (aggregate_type, aggregate_id, version);


--
-- Name: index_platform_events_on_event_type; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_platform_events_on_event_type ON public.platform_events USING btree (event_type);


--
-- Name: index_platform_events_on_occurred_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_platform_events_on_occurred_at ON public.platform_events USING btree (occurred_at);


--
-- Name: index_platform_outbox_messages_on_platform_event_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_platform_outbox_messages_on_platform_event_id ON public.platform_outbox_messages USING btree (platform_event_id);


--
-- Name: index_platform_outbox_messages_on_publishing_claimed_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_platform_outbox_messages_on_publishing_claimed_at ON public.platform_outbox_messages USING btree (publishing_claimed_at) WHERE ((status)::text = 'publishing'::text);


--
-- Name: index_platform_outbox_messages_on_retryable_failed; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_platform_outbox_messages_on_retryable_failed ON public.platform_outbox_messages USING btree (status, permanent_failure, updated_at) WHERE (((status)::text = 'failed'::text) AND (permanent_failure = false));


--
-- Name: index_platform_outbox_messages_on_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_platform_outbox_messages_on_status ON public.platform_outbox_messages USING btree (status);


--
-- Name: index_product_variants_on_branch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_product_variants_on_branch_id ON public.product_variants USING btree (branch_id);


--
-- Name: index_product_variants_on_product_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_product_variants_on_product_id ON public.product_variants USING btree (product_id);


--
-- Name: index_product_variants_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_product_variants_on_tenant_id ON public.product_variants USING btree (tenant_id);


--
-- Name: index_product_variants_on_tenant_id_and_branch_id_and_sku; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_product_variants_on_tenant_id_and_branch_id_and_sku ON public.product_variants USING btree (tenant_id, branch_id, sku);


--
-- Name: index_product_variants_on_tenant_id_and_product_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_product_variants_on_tenant_id_and_product_id ON public.product_variants USING btree (tenant_id, product_id);


--
-- Name: index_products_on_embedding; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_products_on_embedding ON public.products USING hnsw (embedding public.vector_cosine_ops);


--
-- Name: index_products_on_tags; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_products_on_tags ON public.products USING gin (tags);


--
-- Name: index_products_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_products_on_tenant_id ON public.products USING btree (tenant_id);


--
-- Name: index_products_on_tenant_id_and_active; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_products_on_tenant_id_and_active ON public.products USING btree (tenant_id, active);


--
-- Name: index_products_on_tenant_id_and_category; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_products_on_tenant_id_and_category ON public.products USING btree (tenant_id, category);


--
-- Name: index_products_on_tenant_id_and_slug; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_products_on_tenant_id_and_slug ON public.products USING btree (tenant_id, slug);


--
-- Name: index_role_permissions_on_permission_action_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_role_permissions_on_permission_action_id ON public.role_permissions USING btree (permission_action_id);


--
-- Name: index_role_permissions_on_role_and_action; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_role_permissions_on_role_and_action ON public.role_permissions USING btree (role_id, permission_action_id);


--
-- Name: index_role_permissions_on_role_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_role_permissions_on_role_id ON public.role_permissions USING btree (role_id);


--
-- Name: index_roles_on_global_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_roles_on_global_key ON public.roles USING btree (key) WHERE (tenant_id IS NULL);


--
-- Name: index_roles_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_roles_on_tenant_id ON public.roles USING btree (tenant_id);


--
-- Name: index_roles_on_tenant_id_and_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_roles_on_tenant_id_and_key ON public.roles USING btree (tenant_id, key) WHERE (tenant_id IS NOT NULL);


--
-- Name: index_social_posts_on_branch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_social_posts_on_branch_id ON public.social_posts USING btree (branch_id);


--
-- Name: index_social_posts_on_product_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_social_posts_on_product_id ON public.social_posts USING btree (product_id);


--
-- Name: index_social_posts_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_social_posts_on_tenant_id ON public.social_posts USING btree (tenant_id);


--
-- Name: index_social_posts_on_tenant_id_and_branch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_social_posts_on_tenant_id_and_branch_id ON public.social_posts USING btree (tenant_id, branch_id);


--
-- Name: index_social_posts_on_tenant_id_and_ig_media_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_social_posts_on_tenant_id_and_ig_media_id ON public.social_posts USING btree (tenant_id, ig_media_id) WHERE (ig_media_id IS NOT NULL);


--
-- Name: index_social_posts_on_tenant_id_and_media_type; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_social_posts_on_tenant_id_and_media_type ON public.social_posts USING btree (tenant_id, media_type);


--
-- Name: index_social_posts_on_tenant_id_and_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_social_posts_on_tenant_id_and_status ON public.social_posts USING btree (tenant_id, status);


--
-- Name: index_tenants_on_slug; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_tenants_on_slug ON public.tenants USING btree (slug);


--
-- Name: index_tenants_on_whatsapp_phone_number_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_tenants_on_whatsapp_phone_number_id ON public.tenants USING btree (whatsapp_phone_number_id) WHERE (whatsapp_phone_number_id IS NOT NULL);


--
-- Name: index_users_on_email; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_users_on_email ON public.users USING btree (email);


--
-- Name: social_posts fk_rails_007580c623; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.social_posts
    ADD CONSTRAINT fk_rails_007580c623 FOREIGN KEY (branch_id) REFERENCES public.branches(id);


--
-- Name: conversations fk_rails_0b377c0819; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.conversations
    ADD CONSTRAINT fk_rails_0b377c0819 FOREIGN KEY (product_variant_id) REFERENCES public.product_variants(id);


--
-- Name: role_permissions fk_rails_2341ea8e8d; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.role_permissions
    ADD CONSTRAINT fk_rails_2341ea8e8d FOREIGN KEY (permission_action_id) REFERENCES public.permission_actions(id);


--
-- Name: outbox_messages fk_rails_3f8d90ef2c; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.outbox_messages
    ADD CONSTRAINT fk_rails_3f8d90ef2c FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: conversations fk_rails_48f3eb830e; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.conversations
    ADD CONSTRAINT fk_rails_48f3eb830e FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: domain_events fk_rails_55259740f8; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.domain_events
    ADD CONSTRAINT fk_rails_55259740f8 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: role_permissions fk_rails_60126080bd; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.role_permissions
    ADD CONSTRAINT fk_rails_60126080bd FOREIGN KEY (role_id) REFERENCES public.roles(id);


--
-- Name: product_variants fk_rails_66387557fd; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.product_variants
    ADD CONSTRAINT fk_rails_66387557fd FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: messages fk_rails_6e19b67e8c; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.messages
    ADD CONSTRAINT fk_rails_6e19b67e8c FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: messages fk_rails_77d6db1222; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.messages
    ADD CONSTRAINT fk_rails_77d6db1222 FOREIGN KEY (branch_id) REFERENCES public.branches(id);


--
-- Name: messages fk_rails_7f927086d2; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.messages
    ADD CONSTRAINT fk_rails_7f927086d2 FOREIGN KEY (conversation_id) REFERENCES public.conversations(id);


--
-- Name: social_posts fk_rails_7fd929750c; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.social_posts
    ADD CONSTRAINT fk_rails_7fd929750c FOREIGN KEY (product_id) REFERENCES public.products(id);


--
-- Name: membership_branches fk_rails_83d9a39814; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.membership_branches
    ADD CONSTRAINT fk_rails_83d9a39814 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: memberships fk_rails_99326fb65d; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.memberships
    ADD CONSTRAINT fk_rails_99326fb65d FOREIGN KEY (user_id) REFERENCES public.users(id);


--
-- Name: active_storage_variant_records fk_rails_993965df05; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.active_storage_variant_records
    ADD CONSTRAINT fk_rails_993965df05 FOREIGN KEY (blob_id) REFERENCES public.active_storage_blobs(id);


--
-- Name: branches fk_rails_9e96591677; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.branches
    ADD CONSTRAINT fk_rails_9e96591677 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: membership_branches fk_rails_a0c9ded0bb; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.membership_branches
    ADD CONSTRAINT fk_rails_a0c9ded0bb FOREIGN KEY (membership_id) REFERENCES public.memberships(id);


--
-- Name: membership_branches fk_rails_a312b60717; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.membership_branches
    ADD CONSTRAINT fk_rails_a312b60717 FOREIGN KEY (branch_id) REFERENCES public.branches(id);


--
-- Name: conversations fk_rails_a83c011e5e; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.conversations
    ADD CONSTRAINT fk_rails_a83c011e5e FOREIGN KEY (product_id) REFERENCES public.products(id);


--
-- Name: memberships fk_rails_a959f0d1fb; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.memberships
    ADD CONSTRAINT fk_rails_a959f0d1fb FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: memberships fk_rails_ab987c7623; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.memberships
    ADD CONSTRAINT fk_rails_ab987c7623 FOREIGN KEY (role_id) REFERENCES public.roles(id);


--
-- Name: active_storage_attachments fk_rails_c3b3935057; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.active_storage_attachments
    ADD CONSTRAINT fk_rails_c3b3935057 FOREIGN KEY (blob_id) REFERENCES public.active_storage_blobs(id);


--
-- Name: product_variants fk_rails_cbdfeece88; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.product_variants
    ADD CONSTRAINT fk_rails_cbdfeece88 FOREIGN KEY (branch_id) REFERENCES public.branches(id);


--
-- Name: roles fk_rails_d7321fcec4; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.roles
    ADD CONSTRAINT fk_rails_d7321fcec4 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: social_posts fk_rails_d8c09742a2; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.social_posts
    ADD CONSTRAINT fk_rails_d8c09742a2 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: product_variants fk_rails_dae52f850b; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.product_variants
    ADD CONSTRAINT fk_rails_dae52f850b FOREIGN KEY (product_id) REFERENCES public.products(id);


--
-- Name: permission_actions fk_rails_f2bb161886; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.permission_actions
    ADD CONSTRAINT fk_rails_f2bb161886 FOREIGN KEY (permission_id) REFERENCES public.permissions(id);


--
-- Name: products fk_rails_fbc24595c9; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.products
    ADD CONSTRAINT fk_rails_fbc24595c9 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: conversations fk_rails_ff7bbf9f7d; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.conversations
    ADD CONSTRAINT fk_rails_ff7bbf9f7d FOREIGN KEY (branch_id) REFERENCES public.branches(id);


--
-- Name: branches; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.branches ENABLE ROW LEVEL SECURITY;

--
-- Name: conversations; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.conversations ENABLE ROW LEVEL SECURITY;

--
-- Name: domain_events; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.domain_events ENABLE ROW LEVEL SECURITY;

--
-- Name: membership_branches; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.membership_branches ENABLE ROW LEVEL SECURITY;

--
-- Name: memberships; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.memberships ENABLE ROW LEVEL SECURITY;

--
-- Name: messages; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.messages ENABLE ROW LEVEL SECURITY;

--
-- Name: outbox_messages; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.outbox_messages ENABLE ROW LEVEL SECURITY;

--
-- Name: product_variants; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.product_variants ENABLE ROW LEVEL SECURITY;

--
-- Name: products; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.products ENABLE ROW LEVEL SECURITY;

--
-- Name: role_permissions; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.role_permissions ENABLE ROW LEVEL SECURITY;

--
-- Name: roles; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.roles ENABLE ROW LEVEL SECURITY;

--
-- Name: social_posts; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.social_posts ENABLE ROW LEVEL SECURITY;

--
-- Name: branches tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.branches USING (((tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::bigint) AND ((current_setting('app.current_scope'::text, true) = 'tenant'::text) OR (id = ANY ((string_to_array(NULLIF(current_setting('app.current_branch_ids'::text, true), ''::text), ','::text))::bigint[]))))) WITH CHECK (((tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::bigint) AND ((current_setting('app.current_scope'::text, true) = 'tenant'::text) OR (id = ANY ((string_to_array(NULLIF(current_setting('app.current_branch_ids'::text, true), ''::text), ','::text))::bigint[])))));


--
-- Name: conversations tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.conversations USING (((tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::bigint) AND ((current_setting('app.current_scope'::text, true) = 'tenant'::text) OR (branch_id = ANY ((string_to_array(NULLIF(current_setting('app.current_branch_ids'::text, true), ''::text), ','::text))::bigint[]))))) WITH CHECK (((tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::bigint) AND ((current_setting('app.current_scope'::text, true) = 'tenant'::text) OR (branch_id = ANY ((string_to_array(NULLIF(current_setting('app.current_branch_ids'::text, true), ''::text), ','::text))::bigint[])))));


--
-- Name: domain_events tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.domain_events USING ((tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::bigint));


--
-- Name: membership_branches tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.membership_branches USING (((tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::bigint) AND ((current_setting('app.current_scope'::text, true) = 'tenant'::text) OR (branch_id = ANY ((string_to_array(NULLIF(current_setting('app.current_branch_ids'::text, true), ''::text), ','::text))::bigint[]))))) WITH CHECK (((tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::bigint) AND ((current_setting('app.current_scope'::text, true) = 'tenant'::text) OR (branch_id = ANY ((string_to_array(NULLIF(current_setting('app.current_branch_ids'::text, true), ''::text), ','::text))::bigint[])))));


--
-- Name: memberships tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.memberships USING ((tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::bigint));


--
-- Name: messages tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.messages USING (((tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::bigint) AND ((current_setting('app.current_scope'::text, true) = 'tenant'::text) OR (branch_id = ANY ((string_to_array(NULLIF(current_setting('app.current_branch_ids'::text, true), ''::text), ','::text))::bigint[]))))) WITH CHECK (((tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::bigint) AND ((current_setting('app.current_scope'::text, true) = 'tenant'::text) OR (branch_id = ANY ((string_to_array(NULLIF(current_setting('app.current_branch_ids'::text, true), ''::text), ','::text))::bigint[])))));


--
-- Name: outbox_messages tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.outbox_messages USING ((tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::bigint));


--
-- Name: product_variants tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.product_variants USING (((tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::bigint) AND ((current_setting('app.current_scope'::text, true) = 'tenant'::text) OR (branch_id = ANY ((string_to_array(NULLIF(current_setting('app.current_branch_ids'::text, true), ''::text), ','::text))::bigint[]))))) WITH CHECK (((tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::bigint) AND ((current_setting('app.current_scope'::text, true) = 'tenant'::text) OR (branch_id = ANY ((string_to_array(NULLIF(current_setting('app.current_branch_ids'::text, true), ''::text), ','::text))::bigint[])))));


--
-- Name: products tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.products USING ((tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::bigint)) WITH CHECK ((tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::bigint));


--
-- Name: role_permissions tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.role_permissions USING ((EXISTS ( SELECT 1
   FROM public.roles
  WHERE ((roles.id = role_permissions.role_id) AND ((roles.tenant_id IS NULL) OR (roles.tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::bigint)))))) WITH CHECK ((EXISTS ( SELECT 1
   FROM public.roles
  WHERE ((roles.id = role_permissions.role_id) AND ((roles.tenant_id IS NULL) OR (roles.tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::bigint))))));


--
-- Name: roles tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.roles USING (((tenant_id IS NULL) OR (tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::bigint))) WITH CHECK (((tenant_id IS NULL) OR (tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::bigint)));


--
-- Name: social_posts tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.social_posts USING (((tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::bigint) AND ((current_setting('app.current_scope'::text, true) = 'tenant'::text) OR (branch_id = ANY ((string_to_array(NULLIF(current_setting('app.current_branch_ids'::text, true), ''::text), ','::text))::bigint[]))))) WITH CHECK (((tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::bigint) AND ((current_setting('app.current_scope'::text, true) = 'tenant'::text) OR (branch_id = ANY ((string_to_array(NULLIF(current_setting('app.current_branch_ids'::text, true), ''::text), ','::text))::bigint[])))));


--
-- PostgreSQL database dump complete
--

SET search_path TO "$user", public;

INSERT INTO "schema_migrations" (version) VALUES
('20261225000030'),
('20261225000029'),
('20261225000028'),
('20261225000027'),
('20261225000026'),
('20261225000025'),
('20261225000024'),
('20261225000023'),
('20261225000022'),
('20261225000021'),
('20261225000020'),
('20261225000019'),
('20261225000018'),
('20261225000017'),
('20261225000016'),
('20261225000015'),
('20261225000014'),
('20261225000013'),
('20261225000012'),
('20261225000011'),
('20261225000010'),
('20261225000009'),
('20261225000008'),
('20261225000007'),
('20261225000006'),
('20261223224847'),
('20261223000002');


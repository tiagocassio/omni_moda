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
-- Name: next_domain_event_version(text, uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.next_domain_event_version(p_aggregate_type text, p_aggregate_id uuid) RETURNS bigint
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
    id uuid DEFAULT uuidv7() NOT NULL,
    name character varying NOT NULL,
    record_type character varying NOT NULL,
    record_id uuid NOT NULL,
    blob_id uuid NOT NULL,
    created_at timestamp(6) without time zone NOT NULL
);


--
-- Name: active_storage_blobs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.active_storage_blobs (
    id uuid DEFAULT uuidv7() NOT NULL,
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
-- Name: active_storage_variant_records; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.active_storage_variant_records (
    id uuid DEFAULT uuidv7() NOT NULL,
    blob_id uuid NOT NULL,
    variation_digest character varying NOT NULL
);


--
-- Name: agent_runs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.agent_runs (
    id uuid DEFAULT uuidv7() NOT NULL,
    tenant_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    conversation_id uuid NOT NULL,
    inbound_message_id uuid,
    status character varying DEFAULT 'queued'::character varying NOT NULL,
    model_name character varying,
    prompt_tokens integer DEFAULT 0 NOT NULL,
    completion_tokens integer DEFAULT 0 NOT NULL,
    tool_calls_count integer DEFAULT 0 NOT NULL,
    latency_milliseconds integer DEFAULT 0 NOT NULL,
    error_message text,
    response_text text,
    metadata jsonb DEFAULT '{}'::jsonb NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT agent_runs_completion_tokens_non_negative CHECK ((completion_tokens >= 0)),
    CONSTRAINT agent_runs_latency_milliseconds_non_negative CHECK ((latency_milliseconds >= 0)),
    CONSTRAINT agent_runs_prompt_tokens_non_negative CHECK ((prompt_tokens >= 0)),
    CONSTRAINT agent_runs_status_valid CHECK (((status)::text = ANY (ARRAY[('queued'::character varying)::text, ('running'::character varying)::text, ('completed'::character varying)::text, ('handoff'::character varying)::text, ('failed'::character varying)::text]))),
    CONSTRAINT agent_runs_tool_calls_count_non_negative CHECK ((tool_calls_count >= 0))
);

ALTER TABLE ONLY public.agent_runs FORCE ROW LEVEL SECURITY;


--
-- Name: agent_tool_calls; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.agent_tool_calls (
    id uuid DEFAULT uuidv7() NOT NULL,
    tenant_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    agent_run_id uuid NOT NULL,
    tool_name character varying NOT NULL,
    arguments_json jsonb DEFAULT '{}'::jsonb NOT NULL,
    result_json jsonb DEFAULT '{}'::jsonb NOT NULL,
    duration_milliseconds integer DEFAULT 0 NOT NULL,
    status character varying DEFAULT 'ok'::character varying NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT agent_tool_calls_duration_milliseconds_non_negative CHECK ((duration_milliseconds >= 0))
);

ALTER TABLE ONLY public.agent_tool_calls FORCE ROW LEVEL SECURITY;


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
    id uuid DEFAULT uuidv7() NOT NULL,
    tenant_id uuid NOT NULL,
    name character varying NOT NULL,
    slug character varying NOT NULL,
    code character varying,
    is_headquarters boolean DEFAULT false NOT NULL,
    whatsapp_phone character varying,
    instagram_handle character varying,
    active boolean DEFAULT true NOT NULL,
    whatsapp_base_url character varying,
    webhook_verify_token text,
    instagram_user_id character varying,
    whatsapp_phone_number_id character varying,
    whatsapp_access_token text,
    whatsapp_webhook_secret text,
    instagram_access_token text,
    instagram_app_secret text,
    instagram_webhook_verify_token text,
    payment_settings text,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);

ALTER TABLE ONLY public.branches FORCE ROW LEVEL SECURITY;


--
-- Name: conversations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.conversations (
    id uuid DEFAULT uuidv7() NOT NULL,
    tenant_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    product_id uuid,
    product_variant_id uuid,
    channel character varying DEFAULT 'whatsapp'::character varying NOT NULL,
    external_user_id character varying NOT NULL,
    customer_name character varying,
    status character varying DEFAULT 'open'::character varying NOT NULL,
    opt_in_try_on_at timestamp(6) without time zone,
    last_message_at timestamp(6) without time zone,
    last_message_preview character varying,
    unread_count integer DEFAULT 0 NOT NULL,
    instagram_media_id character varying,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT conversations_channel_valid CHECK (((channel)::text = ANY (ARRAY[('instagram'::character varying)::text, ('whatsapp'::character varying)::text]))),
    CONSTRAINT conversations_status_valid CHECK (((status)::text = ANY (ARRAY[('open'::character varying)::text, ('handoff'::character varying)::text, ('closed'::character varying)::text])))
);

ALTER TABLE ONLY public.conversations FORCE ROW LEVEL SECURITY;


--
-- Name: domain_events; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.domain_events (
    id uuid DEFAULT uuidv7() NOT NULL,
    tenant_id uuid NOT NULL,
    aggregate_type character varying NOT NULL,
    aggregate_id uuid NOT NULL,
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
    id uuid DEFAULT uuidv7() NOT NULL,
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
    id uuid DEFAULT uuidv7() NOT NULL,
    tenant_id uuid NOT NULL,
    membership_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);

ALTER TABLE ONLY public.membership_branches FORCE ROW LEVEL SECURITY;


--
-- Name: memberships; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.memberships (
    id uuid DEFAULT uuidv7() NOT NULL,
    tenant_id uuid NOT NULL,
    user_id uuid NOT NULL,
    role_id uuid NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);

ALTER TABLE ONLY public.memberships FORCE ROW LEVEL SECURITY;


--
-- Name: messages; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.messages (
    id uuid DEFAULT uuidv7() NOT NULL,
    tenant_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    conversation_id uuid NOT NULL,
    direction character varying NOT NULL,
    status character varying DEFAULT 'received'::character varying NOT NULL,
    content text DEFAULT ''::text NOT NULL,
    media_url character varying,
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
-- Name: order_items; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.order_items (
    id uuid DEFAULT uuidv7() NOT NULL,
    tenant_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    order_id uuid NOT NULL,
    product_variant_id uuid NOT NULL,
    sku_snapshot character varying NOT NULL,
    title_snapshot character varying NOT NULL,
    quantity integer NOT NULL,
    unit_price_cents integer NOT NULL,
    total_price_cents integer NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT order_items_quantity_positive CHECK ((quantity > 0)),
    CONSTRAINT order_items_total_price_cents_non_negative CHECK ((total_price_cents >= 0)),
    CONSTRAINT order_items_unit_price_cents_non_negative CHECK ((unit_price_cents >= 0))
);

ALTER TABLE ONLY public.order_items FORCE ROW LEVEL SECURITY;


--
-- Name: orders; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.orders (
    id uuid DEFAULT uuidv7() NOT NULL,
    tenant_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    conversation_id uuid,
    stock_reservation_id uuid,
    code character varying NOT NULL,
    customer_name character varying NOT NULL,
    customer_contact character varying NOT NULL,
    channel character varying DEFAULT 'storefront'::character varying NOT NULL,
    status character varying DEFAULT 'pending_payment'::character varying NOT NULL,
    subtotal_cents integer DEFAULT 0 NOT NULL,
    total_cents integer DEFAULT 0 NOT NULL,
    paid_at timestamp(6) without time zone,
    metadata jsonb DEFAULT '{}'::jsonb NOT NULL,
    idempotency_key character varying(255),
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT orders_channel_valid CHECK (((channel)::text = ANY (ARRAY[('storefront'::character varying)::text, ('whatsapp'::character varying)::text, ('instagram'::character varying)::text, ('admin'::character varying)::text]))),
    CONSTRAINT orders_status_valid CHECK (((status)::text = ANY (ARRAY[('pending_payment'::character varying)::text, ('paid'::character varying)::text, ('fulfilled'::character varying)::text, ('cancelled'::character varying)::text, ('expired'::character varying)::text]))),
    CONSTRAINT orders_subtotal_cents_non_negative CHECK ((subtotal_cents >= 0)),
    CONSTRAINT orders_total_cents_non_negative CHECK ((total_cents >= 0))
);

ALTER TABLE ONLY public.orders FORCE ROW LEVEL SECURITY;


--
-- Name: outbox_messages; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.outbox_messages (
    id uuid DEFAULT uuidv7() NOT NULL,
    domain_event_id uuid NOT NULL,
    tenant_id uuid NOT NULL,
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
-- Name: payment_attempts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.payment_attempts (
    id uuid DEFAULT uuidv7() NOT NULL,
    tenant_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    order_id uuid NOT NULL,
    pix_payment_id uuid,
    payment_integration_id uuid,
    payment_method character varying NOT NULL,
    provider character varying NOT NULL,
    status character varying DEFAULT 'pending'::character varying NOT NULL,
    external_reference character varying,
    transaction_id character varying,
    error_code character varying,
    error_message text,
    duration_milliseconds integer,
    metadata jsonb DEFAULT '{}'::jsonb NOT NULL,
    started_at timestamp(6) without time zone NOT NULL,
    finished_at timestamp(6) without time zone,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT payment_attempts_duration_non_negative CHECK (((duration_milliseconds IS NULL) OR (duration_milliseconds >= 0))),
    CONSTRAINT payment_attempts_payment_method_valid CHECK (((payment_method)::text = ANY (ARRAY[('pix'::character varying)::text, ('boleto'::character varying)::text, ('card'::character varying)::text]))),
    CONSTRAINT payment_attempts_status_valid CHECK (((status)::text = ANY (ARRAY[('pending'::character varying)::text, ('succeeded'::character varying)::text, ('failed'::character varying)::text, ('unknown'::character varying)::text])))
);

ALTER TABLE ONLY public.payment_attempts FORCE ROW LEVEL SECURITY;


--
-- Name: payment_integrations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.payment_integrations (
    id uuid DEFAULT uuidv7() NOT NULL,
    provider character varying NOT NULL,
    active boolean DEFAULT false NOT NULL,
    settings jsonb DEFAULT '{}'::jsonb NOT NULL,
    credentials text,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


--
-- Name: payment_routes; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.payment_routes (
    id uuid DEFAULT uuidv7() NOT NULL,
    payment_integration_id uuid NOT NULL,
    payment_method character varying NOT NULL,
    priority integer NOT NULL,
    enabled boolean DEFAULT true NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT payment_routes_payment_method_valid CHECK (((payment_method)::text = ANY (ARRAY[('pix'::character varying)::text, ('boleto'::character varying)::text, ('card'::character varying)::text, ('all'::character varying)::text]))),
    CONSTRAINT payment_routes_priority_positive CHECK ((priority > 0))
);


--
-- Name: permission_actions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.permission_actions (
    id uuid DEFAULT uuidv7() NOT NULL,
    permission_id uuid NOT NULL,
    action character varying NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


--
-- Name: permissions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.permissions (
    id uuid DEFAULT uuidv7() NOT NULL,
    key character varying NOT NULL,
    resource character varying NOT NULL,
    description character varying,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


--
-- Name: pix_payments; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.pix_payments (
    id uuid DEFAULT uuidv7() NOT NULL,
    tenant_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    order_id uuid NOT NULL,
    provider character varying DEFAULT 'stub'::character varying NOT NULL,
    external_reference character varying,
    transaction_id character varying,
    qr_code_payload text,
    status character varying DEFAULT 'pending'::character varying NOT NULL,
    amount_cents integer NOT NULL,
    expires_at timestamp(6) without time zone NOT NULL,
    paid_at timestamp(6) without time zone,
    raw_payload jsonb DEFAULT '{}'::jsonb NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT pix_payments_amount_cents_non_negative CHECK ((amount_cents >= 0)),
    CONSTRAINT pix_payments_status_valid CHECK (((status)::text = ANY (ARRAY[('pending'::character varying)::text, ('paid'::character varying)::text, ('expired'::character varying)::text, ('failed'::character varying)::text])))
);

ALTER TABLE ONLY public.pix_payments FORCE ROW LEVEL SECURITY;


--
-- Name: platform_events; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.platform_events (
    id uuid DEFAULT uuidv7() NOT NULL,
    aggregate_type character varying NOT NULL,
    aggregate_id uuid NOT NULL,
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
    id uuid DEFAULT uuidv7() NOT NULL,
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
    id uuid DEFAULT uuidv7() NOT NULL,
    tenant_id uuid NOT NULL,
    product_id uuid NOT NULL,
    branch_id uuid NOT NULL,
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
-- Name: products; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.products (
    id uuid DEFAULT uuidv7() NOT NULL,
    tenant_id uuid NOT NULL,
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
-- Name: role_permissions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.role_permissions (
    id uuid DEFAULT uuidv7() NOT NULL,
    role_id uuid NOT NULL,
    permission_action_id uuid NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);

ALTER TABLE ONLY public.role_permissions FORCE ROW LEVEL SECURITY;


--
-- Name: roles; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.roles (
    id uuid DEFAULT uuidv7() NOT NULL,
    tenant_id uuid,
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
-- Name: schema_migrations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.schema_migrations (
    version character varying NOT NULL
);


--
-- Name: social_posts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.social_posts (
    id uuid DEFAULT uuidv7() NOT NULL,
    tenant_id uuid NOT NULL,
    product_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    instagram_media_id character varying,
    instagram_container_id character varying,
    media_type character varying DEFAULT 'image'::character varying NOT NULL,
    status character varying DEFAULT 'draft'::character varying NOT NULL,
    caption text,
    permalink character varying,
    error_message text,
    published_at timestamp(6) without time zone,
    highlight_pinned_at timestamp(6) without time zone,
    highlight_category character varying,
    photo_attachment_ids uuid[] DEFAULT '{}'::uuid[] NOT NULL,
    video_url character varying,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT social_posts_media_type_valid CHECK (((media_type)::text = ANY (ARRAY[('image'::character varying)::text, ('carousel'::character varying)::text, ('reels'::character varying)::text, ('stories'::character varying)::text]))),
    CONSTRAINT social_posts_status_valid CHECK (((status)::text = ANY (ARRAY[('draft'::character varying)::text, ('creating_container'::character varying)::text, ('processing'::character varying)::text, ('published'::character varying)::text, ('failed'::character varying)::text])))
);

ALTER TABLE ONLY public.social_posts FORCE ROW LEVEL SECURITY;


--
-- Name: stock_reservations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.stock_reservations (
    id uuid DEFAULT uuidv7() NOT NULL,
    tenant_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    product_variant_id uuid NOT NULL,
    conversation_id uuid,
    external_customer_reference character varying NOT NULL,
    quantity integer NOT NULL,
    status character varying DEFAULT 'active'::character varying NOT NULL,
    expires_at timestamp(6) without time zone NOT NULL,
    released_at timestamp(6) without time zone,
    metadata jsonb DEFAULT '{}'::jsonb NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT stock_reservations_quantity_positive CHECK ((quantity > 0)),
    CONSTRAINT stock_reservations_status_valid CHECK (((status)::text = ANY (ARRAY[('active'::character varying)::text, ('converted'::character varying)::text, ('expired'::character varying)::text, ('cancelled'::character varying)::text])))
);

ALTER TABLE ONLY public.stock_reservations FORCE ROW LEVEL SECURITY;


--
-- Name: tenants; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.tenants (
    id uuid DEFAULT uuidv7() NOT NULL,
    name character varying NOT NULL,
    slug character varying NOT NULL,
    whatsapp_driver character varying DEFAULT 'wuzapi'::character varying NOT NULL,
    instagram_access_token text,
    instagram_app_secret text,
    instagram_webhook_verify_token text,
    whatsapp_access_token text,
    whatsapp_webhook_secret text,
    whatsapp_base_url character varying,
    whatsapp_phone character varying,
    instagram_handle character varying,
    bio text,
    instagram_user_id character varying,
    webhook_verify_token text,
    whatsapp_phone_number_id character varying,
    whatsapp_business_account_id character varying,
    ai_agent_enabled boolean DEFAULT true NOT NULL,
    ai_handoff_on_low_confidence boolean DEFAULT true NOT NULL,
    ai_system_prompt_override text,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


--
-- Name: try_on_consents; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.try_on_consents (
    id uuid DEFAULT uuidv7() NOT NULL,
    tenant_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    conversation_id uuid,
    channel character varying NOT NULL,
    external_user_id character varying NOT NULL,
    consent_version character varying NOT NULL,
    granted_at timestamp(6) without time zone NOT NULL,
    revoked_at timestamp(6) without time zone,
    expires_at timestamp(6) without time zone,
    ip_hash character varying,
    user_agent_hash character varying,
    metadata jsonb DEFAULT '{}'::jsonb NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT try_on_consents_channel_valid CHECK (((channel)::text = ANY (ARRAY[('instagram'::character varying)::text, ('whatsapp'::character varying)::text, ('storefront'::character varying)::text])))
);

ALTER TABLE ONLY public.try_on_consents FORCE ROW LEVEL SECURITY;


--
-- Name: try_on_jobs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.try_on_jobs (
    id uuid DEFAULT uuidv7() NOT NULL,
    tenant_id uuid NOT NULL,
    branch_id uuid NOT NULL,
    try_on_consent_id uuid NOT NULL,
    conversation_id uuid,
    product_id uuid NOT NULL,
    product_variant_id uuid,
    status character varying DEFAULT 'pending_consent'::character varying NOT NULL,
    provider character varying DEFAULT 'stub'::character varying NOT NULL,
    external_job_id character varying,
    error_message text,
    expires_at timestamp(6) without time zone NOT NULL,
    deleted_at timestamp(6) without time zone,
    completed_at timestamp(6) without time zone,
    metadata jsonb DEFAULT '{}'::jsonb NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT try_on_jobs_status_valid CHECK (((status)::text = ANY (ARRAY[('pending_consent'::character varying)::text, ('queued'::character varying)::text, ('processing'::character varying)::text, ('completed'::character varying)::text, ('failed'::character varying)::text, ('expired'::character varying)::text, ('deleted'::character varying)::text])))
);

ALTER TABLE ONLY public.try_on_jobs FORCE ROW LEVEL SECURITY;


--
-- Name: users; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.users (
    id uuid DEFAULT uuidv7() NOT NULL,
    email character varying NOT NULL,
    name character varying NOT NULL,
    password_digest character varying NOT NULL,
    admin boolean DEFAULT false NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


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
-- Name: agent_runs agent_runs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.agent_runs
    ADD CONSTRAINT agent_runs_pkey PRIMARY KEY (id);


--
-- Name: agent_tool_calls agent_tool_calls_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.agent_tool_calls
    ADD CONSTRAINT agent_tool_calls_pkey PRIMARY KEY (id);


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
-- Name: order_items order_items_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.order_items
    ADD CONSTRAINT order_items_pkey PRIMARY KEY (id);


--
-- Name: orders orders_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.orders
    ADD CONSTRAINT orders_pkey PRIMARY KEY (id);


--
-- Name: outbox_messages outbox_messages_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.outbox_messages
    ADD CONSTRAINT outbox_messages_pkey PRIMARY KEY (id);


--
-- Name: payment_attempts payment_attempts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_attempts
    ADD CONSTRAINT payment_attempts_pkey PRIMARY KEY (id);


--
-- Name: payment_integrations payment_integrations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_integrations
    ADD CONSTRAINT payment_integrations_pkey PRIMARY KEY (id);


--
-- Name: payment_routes payment_routes_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_routes
    ADD CONSTRAINT payment_routes_pkey PRIMARY KEY (id);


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
-- Name: pix_payments pix_payments_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.pix_payments
    ADD CONSTRAINT pix_payments_pkey PRIMARY KEY (id);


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
-- Name: stock_reservations stock_reservations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_reservations
    ADD CONSTRAINT stock_reservations_pkey PRIMARY KEY (id);


--
-- Name: tenants tenants_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tenants
    ADD CONSTRAINT tenants_pkey PRIMARY KEY (id);


--
-- Name: try_on_consents try_on_consents_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.try_on_consents
    ADD CONSTRAINT try_on_consents_pkey PRIMARY KEY (id);


--
-- Name: try_on_jobs try_on_jobs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.try_on_jobs
    ADD CONSTRAINT try_on_jobs_pkey PRIMARY KEY (id);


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
-- Name: idx_on_tenant_id_conversation_id_created_at_8814404375; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_on_tenant_id_conversation_id_created_at_8814404375 ON public.agent_runs USING btree (tenant_id, conversation_id, created_at);


--
-- Name: idx_on_tenant_id_external_customer_reference_a6547e0d47; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_on_tenant_id_external_customer_reference_a6547e0d47 ON public.stock_reservations USING btree (tenant_id, external_customer_reference);


--
-- Name: idx_on_tenant_id_order_id_started_at_9416497301; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_on_tenant_id_order_id_started_at_9416497301 ON public.payment_attempts USING btree (tenant_id, order_id, started_at);


--
-- Name: idx_on_tenant_id_product_variant_id_status_06a563b182; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_on_tenant_id_product_variant_id_status_06a563b182 ON public.stock_reservations USING btree (tenant_id, product_variant_id, status);


--
-- Name: idx_on_tenant_id_status_expires_at_4b94eb3894; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_on_tenant_id_status_expires_at_4b94eb3894 ON public.stock_reservations USING btree (tenant_id, status, expires_at);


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
-- Name: index_agent_runs_on_branch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_agent_runs_on_branch_id ON public.agent_runs USING btree (branch_id);


--
-- Name: index_agent_runs_on_conversation_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_agent_runs_on_conversation_id ON public.agent_runs USING btree (conversation_id);


--
-- Name: index_agent_runs_on_inbound_message_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_agent_runs_on_inbound_message_id ON public.agent_runs USING btree (inbound_message_id);


--
-- Name: index_agent_runs_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_agent_runs_on_tenant_id ON public.agent_runs USING btree (tenant_id);


--
-- Name: index_agent_runs_on_tenant_id_and_branch_id_and_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_agent_runs_on_tenant_id_and_branch_id_and_status ON public.agent_runs USING btree (tenant_id, branch_id, status);


--
-- Name: index_agent_tool_calls_on_agent_run_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_agent_tool_calls_on_agent_run_id ON public.agent_tool_calls USING btree (agent_run_id);


--
-- Name: index_agent_tool_calls_on_agent_run_id_and_created_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_agent_tool_calls_on_agent_run_id_and_created_at ON public.agent_tool_calls USING btree (agent_run_id, created_at);


--
-- Name: index_agent_tool_calls_on_branch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_agent_tool_calls_on_branch_id ON public.agent_tool_calls USING btree (branch_id);


--
-- Name: index_agent_tool_calls_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_agent_tool_calls_on_tenant_id ON public.agent_tool_calls USING btree (tenant_id);


--
-- Name: index_agent_tool_calls_on_tenant_id_and_branch_id_and_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_agent_tool_calls_on_tenant_id_and_branch_id_and_status ON public.agent_tool_calls USING btree (tenant_id, branch_id, status);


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
-- Name: index_branches_on_tenant_id_and_instagram_user_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_branches_on_tenant_id_and_instagram_user_id ON public.branches USING btree (tenant_id, instagram_user_id) WHERE (instagram_user_id IS NOT NULL);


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
-- Name: index_conversations_on_tenant_channel_user; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_conversations_on_tenant_channel_user ON public.conversations USING btree (tenant_id, channel, external_user_id);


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
-- Name: index_messages_on_tenant_external_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_messages_on_tenant_external_id ON public.messages USING btree (tenant_id, external_message_id) WHERE (external_message_id IS NOT NULL);


--
-- Name: index_messages_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_messages_on_tenant_id ON public.messages USING btree (tenant_id);


--
-- Name: index_messages_on_tenant_id_and_branch_id_and_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_messages_on_tenant_id_and_branch_id_and_status ON public.messages USING btree (tenant_id, branch_id, status);


--
-- Name: index_order_items_on_branch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_order_items_on_branch_id ON public.order_items USING btree (branch_id);


--
-- Name: index_order_items_on_order_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_order_items_on_order_id ON public.order_items USING btree (order_id);


--
-- Name: index_order_items_on_product_variant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_order_items_on_product_variant_id ON public.order_items USING btree (product_variant_id);


--
-- Name: index_order_items_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_order_items_on_tenant_id ON public.order_items USING btree (tenant_id);


--
-- Name: index_order_items_on_tenant_id_and_order_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_order_items_on_tenant_id_and_order_id ON public.order_items USING btree (tenant_id, order_id);


--
-- Name: index_order_items_on_tenant_id_and_product_variant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_order_items_on_tenant_id_and_product_variant_id ON public.order_items USING btree (tenant_id, product_variant_id);


--
-- Name: index_orders_on_branch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_orders_on_branch_id ON public.orders USING btree (branch_id);


--
-- Name: index_orders_on_conversation_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_orders_on_conversation_id ON public.orders USING btree (conversation_id);


--
-- Name: index_orders_on_stock_reservation_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_orders_on_stock_reservation_id ON public.orders USING btree (stock_reservation_id);


--
-- Name: index_orders_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_orders_on_tenant_id ON public.orders USING btree (tenant_id);


--
-- Name: index_orders_on_tenant_id_and_branch_id_and_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_orders_on_tenant_id_and_branch_id_and_status ON public.orders USING btree (tenant_id, branch_id, status);


--
-- Name: index_orders_on_tenant_id_and_code; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_orders_on_tenant_id_and_code ON public.orders USING btree (tenant_id, code);


--
-- Name: index_orders_on_tenant_id_and_conversation_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_orders_on_tenant_id_and_conversation_id ON public.orders USING btree (tenant_id, conversation_id);


--
-- Name: index_orders_on_tenant_id_and_created_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_orders_on_tenant_id_and_created_at ON public.orders USING btree (tenant_id, created_at);


--
-- Name: index_orders_on_tenant_id_and_idempotency_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_orders_on_tenant_id_and_idempotency_key ON public.orders USING btree (tenant_id, idempotency_key) WHERE (idempotency_key IS NOT NULL);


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
-- Name: index_payment_attempts_on_branch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_payment_attempts_on_branch_id ON public.payment_attempts USING btree (branch_id);


--
-- Name: index_payment_attempts_on_order_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_payment_attempts_on_order_id ON public.payment_attempts USING btree (order_id);


--
-- Name: index_payment_attempts_on_payment_integration_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_payment_attempts_on_payment_integration_id ON public.payment_attempts USING btree (payment_integration_id);


--
-- Name: index_payment_attempts_on_pix_payment_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_payment_attempts_on_pix_payment_id ON public.payment_attempts USING btree (pix_payment_id);


--
-- Name: index_payment_attempts_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_payment_attempts_on_tenant_id ON public.payment_attempts USING btree (tenant_id);


--
-- Name: index_payment_attempts_on_tenant_id_and_branch_id_and_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_payment_attempts_on_tenant_id_and_branch_id_and_status ON public.payment_attempts USING btree (tenant_id, branch_id, status);


--
-- Name: index_payment_integrations_on_provider; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_payment_integrations_on_provider ON public.payment_integrations USING btree (provider);


--
-- Name: index_payment_routes_on_method_and_integration; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_payment_routes_on_method_and_integration ON public.payment_routes USING btree (payment_method, payment_integration_id);


--
-- Name: index_payment_routes_on_method_and_priority; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_payment_routes_on_method_and_priority ON public.payment_routes USING btree (payment_method, priority) WHERE (enabled = true);


--
-- Name: index_payment_routes_on_payment_integration_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_payment_routes_on_payment_integration_id ON public.payment_routes USING btree (payment_integration_id);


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
-- Name: index_pix_payments_on_branch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_pix_payments_on_branch_id ON public.pix_payments USING btree (branch_id);


--
-- Name: index_pix_payments_on_order_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_pix_payments_on_order_id ON public.pix_payments USING btree (order_id);


--
-- Name: index_pix_payments_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_pix_payments_on_tenant_id ON public.pix_payments USING btree (tenant_id);


--
-- Name: index_pix_payments_on_tenant_id_and_branch_id_and_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_pix_payments_on_tenant_id_and_branch_id_and_status ON public.pix_payments USING btree (tenant_id, branch_id, status);


--
-- Name: index_pix_payments_on_tenant_id_and_external_reference; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_pix_payments_on_tenant_id_and_external_reference ON public.pix_payments USING btree (tenant_id, external_reference) WHERE (external_reference IS NOT NULL);


--
-- Name: index_pix_payments_on_tenant_id_and_order_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_pix_payments_on_tenant_id_and_order_id ON public.pix_payments USING btree (tenant_id, order_id);


--
-- Name: index_pix_payments_on_tenant_id_and_transaction_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_pix_payments_on_tenant_id_and_transaction_id ON public.pix_payments USING btree (tenant_id, transaction_id);


--
-- Name: index_pix_payments_one_pending_per_order; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_pix_payments_one_pending_per_order ON public.pix_payments USING btree (tenant_id, order_id) WHERE ((status)::text = 'pending'::text);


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
-- Name: index_social_posts_on_tenant_id_and_instagram_media_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_social_posts_on_tenant_id_and_instagram_media_id ON public.social_posts USING btree (tenant_id, instagram_media_id) WHERE (instagram_media_id IS NOT NULL);


--
-- Name: index_social_posts_on_tenant_id_and_media_type; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_social_posts_on_tenant_id_and_media_type ON public.social_posts USING btree (tenant_id, media_type);


--
-- Name: index_social_posts_on_tenant_id_and_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_social_posts_on_tenant_id_and_status ON public.social_posts USING btree (tenant_id, status);


--
-- Name: index_stock_reservations_on_branch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_stock_reservations_on_branch_id ON public.stock_reservations USING btree (branch_id);


--
-- Name: index_stock_reservations_on_conversation_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_stock_reservations_on_conversation_id ON public.stock_reservations USING btree (conversation_id);


--
-- Name: index_stock_reservations_on_product_variant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_stock_reservations_on_product_variant_id ON public.stock_reservations USING btree (product_variant_id);


--
-- Name: index_stock_reservations_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_stock_reservations_on_tenant_id ON public.stock_reservations USING btree (tenant_id);


--
-- Name: index_stock_reservations_on_tenant_id_and_branch_id_and_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_stock_reservations_on_tenant_id_and_branch_id_and_status ON public.stock_reservations USING btree (tenant_id, branch_id, status);


--
-- Name: index_stock_reservations_on_tenant_id_and_conversation_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_stock_reservations_on_tenant_id_and_conversation_id ON public.stock_reservations USING btree (tenant_id, conversation_id);


--
-- Name: index_tenants_on_slug; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_tenants_on_slug ON public.tenants USING btree (slug);


--
-- Name: index_tenants_on_whatsapp_phone_number_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_tenants_on_whatsapp_phone_number_id ON public.tenants USING btree (whatsapp_phone_number_id) WHERE (whatsapp_phone_number_id IS NOT NULL);


--
-- Name: index_try_on_consents_on_active_lookup; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_try_on_consents_on_active_lookup ON public.try_on_consents USING btree (tenant_id, channel, external_user_id, revoked_at);


--
-- Name: index_try_on_consents_on_branch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_try_on_consents_on_branch_id ON public.try_on_consents USING btree (branch_id);


--
-- Name: index_try_on_consents_on_conversation_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_try_on_consents_on_conversation_id ON public.try_on_consents USING btree (conversation_id);


--
-- Name: index_try_on_consents_on_scope_and_external_user; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_try_on_consents_on_scope_and_external_user ON public.try_on_consents USING btree (tenant_id, branch_id, channel, external_user_id);


--
-- Name: index_try_on_consents_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_try_on_consents_on_tenant_id ON public.try_on_consents USING btree (tenant_id);


--
-- Name: index_try_on_consents_on_tenant_id_and_conversation_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_try_on_consents_on_tenant_id_and_conversation_id ON public.try_on_consents USING btree (tenant_id, conversation_id);


--
-- Name: index_try_on_consents_on_tenant_id_and_expires_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_try_on_consents_on_tenant_id_and_expires_at ON public.try_on_consents USING btree (tenant_id, expires_at);


--
-- Name: index_try_on_jobs_on_branch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_try_on_jobs_on_branch_id ON public.try_on_jobs USING btree (branch_id);


--
-- Name: index_try_on_jobs_on_conversation_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_try_on_jobs_on_conversation_id ON public.try_on_jobs USING btree (conversation_id);


--
-- Name: index_try_on_jobs_on_product_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_try_on_jobs_on_product_id ON public.try_on_jobs USING btree (product_id);


--
-- Name: index_try_on_jobs_on_product_variant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_try_on_jobs_on_product_variant_id ON public.try_on_jobs USING btree (product_variant_id);


--
-- Name: index_try_on_jobs_on_tenant_and_consent; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_try_on_jobs_on_tenant_and_consent ON public.try_on_jobs USING btree (tenant_id, try_on_consent_id);


--
-- Name: index_try_on_jobs_on_tenant_and_external_job_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_try_on_jobs_on_tenant_and_external_job_id ON public.try_on_jobs USING btree (tenant_id, external_job_id) WHERE (external_job_id IS NOT NULL);


--
-- Name: index_try_on_jobs_on_tenant_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_try_on_jobs_on_tenant_id ON public.try_on_jobs USING btree (tenant_id);


--
-- Name: index_try_on_jobs_on_tenant_id_and_branch_id_and_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_try_on_jobs_on_tenant_id_and_branch_id_and_status ON public.try_on_jobs USING btree (tenant_id, branch_id, status);


--
-- Name: index_try_on_jobs_on_tenant_id_and_conversation_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_try_on_jobs_on_tenant_id_and_conversation_id ON public.try_on_jobs USING btree (tenant_id, conversation_id);


--
-- Name: index_try_on_jobs_on_tenant_id_and_product_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_try_on_jobs_on_tenant_id_and_product_id ON public.try_on_jobs USING btree (tenant_id, product_id);


--
-- Name: index_try_on_jobs_on_tenant_id_and_status_and_expires_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_try_on_jobs_on_tenant_id_and_status_and_expires_at ON public.try_on_jobs USING btree (tenant_id, status, expires_at);


--
-- Name: index_try_on_jobs_on_try_on_consent_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_try_on_jobs_on_try_on_consent_id ON public.try_on_jobs USING btree (try_on_consent_id);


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
-- Name: payment_attempts fk_rails_0141e0a14d; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_attempts
    ADD CONSTRAINT fk_rails_0141e0a14d FOREIGN KEY (payment_integration_id) REFERENCES public.payment_integrations(id) ON DELETE SET NULL;


--
-- Name: orders fk_rails_017713c5b5; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.orders
    ADD CONSTRAINT fk_rails_017713c5b5 FOREIGN KEY (conversation_id) REFERENCES public.conversations(id);


--
-- Name: payment_attempts fk_rails_08f9623975; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_attempts
    ADD CONSTRAINT fk_rails_08f9623975 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: conversations fk_rails_0b377c0819; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.conversations
    ADD CONSTRAINT fk_rails_0b377c0819 FOREIGN KEY (product_variant_id) REFERENCES public.product_variants(id);


--
-- Name: order_items fk_rails_0d45dc40fc; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.order_items
    ADD CONSTRAINT fk_rails_0d45dc40fc FOREIGN KEY (branch_id) REFERENCES public.branches(id);


--
-- Name: pix_payments fk_rails_0fdff90757; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.pix_payments
    ADD CONSTRAINT fk_rails_0fdff90757 FOREIGN KEY (branch_id) REFERENCES public.branches(id);


--
-- Name: orders fk_rails_1172a46d74; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.orders
    ADD CONSTRAINT fk_rails_1172a46d74 FOREIGN KEY (branch_id) REFERENCES public.branches(id);


--
-- Name: try_on_consents fk_rails_133e5e5004; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.try_on_consents
    ADD CONSTRAINT fk_rails_133e5e5004 FOREIGN KEY (conversation_id) REFERENCES public.conversations(id);


--
-- Name: try_on_jobs fk_rails_16401c6749; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.try_on_jobs
    ADD CONSTRAINT fk_rails_16401c6749 FOREIGN KEY (product_variant_id) REFERENCES public.product_variants(id);


--
-- Name: payment_routes fk_rails_1bbffdf374; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_routes
    ADD CONSTRAINT fk_rails_1bbffdf374 FOREIGN KEY (payment_integration_id) REFERENCES public.payment_integrations(id) ON DELETE CASCADE;


--
-- Name: role_permissions fk_rails_2341ea8e8d; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.role_permissions
    ADD CONSTRAINT fk_rails_2341ea8e8d FOREIGN KEY (permission_action_id) REFERENCES public.permission_actions(id);


--
-- Name: pix_payments fk_rails_237e4bbe87; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.pix_payments
    ADD CONSTRAINT fk_rails_237e4bbe87 FOREIGN KEY (order_id) REFERENCES public.orders(id) ON DELETE CASCADE;


--
-- Name: orders fk_rails_2d6d7a62dd; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.orders
    ADD CONSTRAINT fk_rails_2d6d7a62dd FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: try_on_jobs fk_rails_2d861e3128; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.try_on_jobs
    ADD CONSTRAINT fk_rails_2d861e3128 FOREIGN KEY (product_id) REFERENCES public.products(id);


--
-- Name: try_on_consents fk_rails_373288978a; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.try_on_consents
    ADD CONSTRAINT fk_rails_373288978a FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: outbox_messages fk_rails_3f8d90ef2c; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.outbox_messages
    ADD CONSTRAINT fk_rails_3f8d90ef2c FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: agent_tool_calls fk_rails_4076509d87; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.agent_tool_calls
    ADD CONSTRAINT fk_rails_4076509d87 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: conversations fk_rails_48f3eb830e; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.conversations
    ADD CONSTRAINT fk_rails_48f3eb830e FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: try_on_jobs fk_rails_4a257b6d22; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.try_on_jobs
    ADD CONSTRAINT fk_rails_4a257b6d22 FOREIGN KEY (conversation_id) REFERENCES public.conversations(id);


--
-- Name: stock_reservations fk_rails_4c47c0cf61; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_reservations
    ADD CONSTRAINT fk_rails_4c47c0cf61 FOREIGN KEY (conversation_id) REFERENCES public.conversations(id);


--
-- Name: domain_events fk_rails_55259740f8; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.domain_events
    ADD CONSTRAINT fk_rails_55259740f8 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: agent_runs fk_rails_55b2ea23f4; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.agent_runs
    ADD CONSTRAINT fk_rails_55b2ea23f4 FOREIGN KEY (branch_id) REFERENCES public.branches(id);


--
-- Name: payment_attempts fk_rails_55d6d8c43a; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_attempts
    ADD CONSTRAINT fk_rails_55d6d8c43a FOREIGN KEY (order_id) REFERENCES public.orders(id) ON DELETE CASCADE;


--
-- Name: role_permissions fk_rails_60126080bd; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.role_permissions
    ADD CONSTRAINT fk_rails_60126080bd FOREIGN KEY (role_id) REFERENCES public.roles(id);


--
-- Name: agent_tool_calls fk_rails_637ac09801; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.agent_tool_calls
    ADD CONSTRAINT fk_rails_637ac09801 FOREIGN KEY (agent_run_id) REFERENCES public.agent_runs(id) ON DELETE CASCADE;


--
-- Name: agent_runs fk_rails_6502dce1e8; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.agent_runs
    ADD CONSTRAINT fk_rails_6502dce1e8 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: product_variants fk_rails_66387557fd; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.product_variants
    ADD CONSTRAINT fk_rails_66387557fd FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: try_on_jobs fk_rails_67eda3d67a; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.try_on_jobs
    ADD CONSTRAINT fk_rails_67eda3d67a FOREIGN KEY (branch_id) REFERENCES public.branches(id);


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
-- Name: payment_attempts fk_rails_7dcf0acb3a; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_attempts
    ADD CONSTRAINT fk_rails_7dcf0acb3a FOREIGN KEY (pix_payment_id) REFERENCES public.pix_payments(id) ON DELETE SET NULL;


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
-- Name: orders fk_rails_897a0d07e4; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.orders
    ADD CONSTRAINT fk_rails_897a0d07e4 FOREIGN KEY (stock_reservation_id) REFERENCES public.stock_reservations(id);


--
-- Name: order_items fk_rails_8c2fba9a20; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.order_items
    ADD CONSTRAINT fk_rails_8c2fba9a20 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: stock_reservations fk_rails_8ecc81973d; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_reservations
    ADD CONSTRAINT fk_rails_8ecc81973d FOREIGN KEY (branch_id) REFERENCES public.branches(id);


--
-- Name: payment_attempts fk_rails_8f1bf21a16; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_attempts
    ADD CONSTRAINT fk_rails_8f1bf21a16 FOREIGN KEY (branch_id) REFERENCES public.branches(id);


--
-- Name: try_on_consents fk_rails_97c45a3275; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.try_on_consents
    ADD CONSTRAINT fk_rails_97c45a3275 FOREIGN KEY (branch_id) REFERENCES public.branches(id);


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
-- Name: stock_reservations fk_rails_a157278e76; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_reservations
    ADD CONSTRAINT fk_rails_a157278e76 FOREIGN KEY (product_variant_id) REFERENCES public.product_variants(id);


--
-- Name: membership_branches fk_rails_a312b60717; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.membership_branches
    ADD CONSTRAINT fk_rails_a312b60717 FOREIGN KEY (branch_id) REFERENCES public.branches(id);


--
-- Name: order_items fk_rails_a64865ed76; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.order_items
    ADD CONSTRAINT fk_rails_a64865ed76 FOREIGN KEY (product_variant_id) REFERENCES public.product_variants(id);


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
-- Name: agent_tool_calls fk_rails_bcba310866; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.agent_tool_calls
    ADD CONSTRAINT fk_rails_bcba310866 FOREIGN KEY (branch_id) REFERENCES public.branches(id);


--
-- Name: active_storage_attachments fk_rails_c3b3935057; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.active_storage_attachments
    ADD CONSTRAINT fk_rails_c3b3935057 FOREIGN KEY (blob_id) REFERENCES public.active_storage_blobs(id);


--
-- Name: stock_reservations fk_rails_c7d91a47a5; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stock_reservations
    ADD CONSTRAINT fk_rails_c7d91a47a5 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: product_variants fk_rails_cbdfeece88; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.product_variants
    ADD CONSTRAINT fk_rails_cbdfeece88 FOREIGN KEY (branch_id) REFERENCES public.branches(id);


--
-- Name: agent_runs fk_rails_d04bacc101; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.agent_runs
    ADD CONSTRAINT fk_rails_d04bacc101 FOREIGN KEY (inbound_message_id) REFERENCES public.messages(id);


--
-- Name: try_on_jobs fk_rails_d15cd2f39c; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.try_on_jobs
    ADD CONSTRAINT fk_rails_d15cd2f39c FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: roles fk_rails_d7321fcec4; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.roles
    ADD CONSTRAINT fk_rails_d7321fcec4 FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


--
-- Name: agent_runs fk_rails_d7990b3285; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.agent_runs
    ADD CONSTRAINT fk_rails_d7990b3285 FOREIGN KEY (conversation_id) REFERENCES public.conversations(id);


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
-- Name: try_on_jobs fk_rails_dc46b341d2; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.try_on_jobs
    ADD CONSTRAINT fk_rails_dc46b341d2 FOREIGN KEY (try_on_consent_id) REFERENCES public.try_on_consents(id);


--
-- Name: order_items fk_rails_e3cb28f071; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.order_items
    ADD CONSTRAINT fk_rails_e3cb28f071 FOREIGN KEY (order_id) REFERENCES public.orders(id) ON DELETE CASCADE;


--
-- Name: permission_actions fk_rails_f2bb161886; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.permission_actions
    ADD CONSTRAINT fk_rails_f2bb161886 FOREIGN KEY (permission_id) REFERENCES public.permissions(id);


--
-- Name: pix_payments fk_rails_f44efcfd3e; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.pix_payments
    ADD CONSTRAINT fk_rails_f44efcfd3e FOREIGN KEY (tenant_id) REFERENCES public.tenants(id);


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
-- Name: agent_runs; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.agent_runs ENABLE ROW LEVEL SECURITY;

--
-- Name: agent_tool_calls; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.agent_tool_calls ENABLE ROW LEVEL SECURITY;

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
-- Name: order_items; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.order_items ENABLE ROW LEVEL SECURITY;

--
-- Name: orders; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.orders ENABLE ROW LEVEL SECURITY;

--
-- Name: outbox_messages; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.outbox_messages ENABLE ROW LEVEL SECURITY;

--
-- Name: payment_attempts; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.payment_attempts ENABLE ROW LEVEL SECURITY;

--
-- Name: pix_payments; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.pix_payments ENABLE ROW LEVEL SECURITY;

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
-- Name: stock_reservations; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.stock_reservations ENABLE ROW LEVEL SECURITY;

--
-- Name: agent_runs tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.agent_runs USING (((tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::uuid) AND ((current_setting('app.current_scope'::text, true) = 'tenant'::text) OR (branch_id = ANY ((string_to_array(NULLIF(current_setting('app.current_branch_ids'::text, true), ''::text), ','::text))::uuid[]))))) WITH CHECK (((tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::uuid) AND ((current_setting('app.current_scope'::text, true) = 'tenant'::text) OR (branch_id = ANY ((string_to_array(NULLIF(current_setting('app.current_branch_ids'::text, true), ''::text), ','::text))::uuid[])))));


--
-- Name: agent_tool_calls tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.agent_tool_calls USING (((tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::uuid) AND ((current_setting('app.current_scope'::text, true) = 'tenant'::text) OR (branch_id = ANY ((string_to_array(NULLIF(current_setting('app.current_branch_ids'::text, true), ''::text), ','::text))::uuid[]))))) WITH CHECK (((tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::uuid) AND ((current_setting('app.current_scope'::text, true) = 'tenant'::text) OR (branch_id = ANY ((string_to_array(NULLIF(current_setting('app.current_branch_ids'::text, true), ''::text), ','::text))::uuid[])))));


--
-- Name: branches tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.branches USING (((tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::uuid) AND ((current_setting('app.current_scope'::text, true) = 'tenant'::text) OR (id = ANY ((string_to_array(NULLIF(current_setting('app.current_branch_ids'::text, true), ''::text), ','::text))::uuid[]))))) WITH CHECK (((tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::uuid) AND ((current_setting('app.current_scope'::text, true) = 'tenant'::text) OR (id = ANY ((string_to_array(NULLIF(current_setting('app.current_branch_ids'::text, true), ''::text), ','::text))::uuid[])))));


--
-- Name: conversations tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.conversations USING (((tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::uuid) AND ((current_setting('app.current_scope'::text, true) = 'tenant'::text) OR (branch_id = ANY ((string_to_array(NULLIF(current_setting('app.current_branch_ids'::text, true), ''::text), ','::text))::uuid[]))))) WITH CHECK (((tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::uuid) AND ((current_setting('app.current_scope'::text, true) = 'tenant'::text) OR (branch_id = ANY ((string_to_array(NULLIF(current_setting('app.current_branch_ids'::text, true), ''::text), ','::text))::uuid[])))));


--
-- Name: domain_events tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.domain_events USING ((tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::uuid)) WITH CHECK ((tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::uuid));


--
-- Name: membership_branches tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.membership_branches USING (((tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::uuid) AND ((current_setting('app.current_scope'::text, true) = 'tenant'::text) OR (branch_id = ANY ((string_to_array(NULLIF(current_setting('app.current_branch_ids'::text, true), ''::text), ','::text))::uuid[]))))) WITH CHECK (((tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::uuid) AND ((current_setting('app.current_scope'::text, true) = 'tenant'::text) OR (branch_id = ANY ((string_to_array(NULLIF(current_setting('app.current_branch_ids'::text, true), ''::text), ','::text))::uuid[])))));


--
-- Name: memberships tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.memberships USING ((tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::uuid)) WITH CHECK ((tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::uuid));


--
-- Name: messages tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.messages USING (((tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::uuid) AND ((current_setting('app.current_scope'::text, true) = 'tenant'::text) OR (branch_id = ANY ((string_to_array(NULLIF(current_setting('app.current_branch_ids'::text, true), ''::text), ','::text))::uuid[]))))) WITH CHECK (((tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::uuid) AND ((current_setting('app.current_scope'::text, true) = 'tenant'::text) OR (branch_id = ANY ((string_to_array(NULLIF(current_setting('app.current_branch_ids'::text, true), ''::text), ','::text))::uuid[])))));


--
-- Name: order_items tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.order_items USING (((tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::uuid) AND ((current_setting('app.current_scope'::text, true) = 'tenant'::text) OR (branch_id = ANY ((string_to_array(NULLIF(current_setting('app.current_branch_ids'::text, true), ''::text), ','::text))::uuid[]))))) WITH CHECK (((tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::uuid) AND ((current_setting('app.current_scope'::text, true) = 'tenant'::text) OR (branch_id = ANY ((string_to_array(NULLIF(current_setting('app.current_branch_ids'::text, true), ''::text), ','::text))::uuid[])))));


--
-- Name: orders tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.orders USING (((tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::uuid) AND ((current_setting('app.current_scope'::text, true) = 'tenant'::text) OR (branch_id = ANY ((string_to_array(NULLIF(current_setting('app.current_branch_ids'::text, true), ''::text), ','::text))::uuid[]))))) WITH CHECK (((tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::uuid) AND ((current_setting('app.current_scope'::text, true) = 'tenant'::text) OR (branch_id = ANY ((string_to_array(NULLIF(current_setting('app.current_branch_ids'::text, true), ''::text), ','::text))::uuid[])))));


--
-- Name: outbox_messages tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.outbox_messages USING ((tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::uuid)) WITH CHECK ((tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::uuid));


--
-- Name: payment_attempts tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.payment_attempts USING (((tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::uuid) AND ((current_setting('app.current_scope'::text, true) = 'tenant'::text) OR (branch_id = ANY ((string_to_array(NULLIF(current_setting('app.current_branch_ids'::text, true), ''::text), ','::text))::uuid[]))))) WITH CHECK (((tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::uuid) AND ((current_setting('app.current_scope'::text, true) = 'tenant'::text) OR (branch_id = ANY ((string_to_array(NULLIF(current_setting('app.current_branch_ids'::text, true), ''::text), ','::text))::uuid[])))));


--
-- Name: pix_payments tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.pix_payments USING (((tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::uuid) AND ((current_setting('app.current_scope'::text, true) = 'tenant'::text) OR (branch_id = ANY ((string_to_array(NULLIF(current_setting('app.current_branch_ids'::text, true), ''::text), ','::text))::uuid[]))))) WITH CHECK (((tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::uuid) AND ((current_setting('app.current_scope'::text, true) = 'tenant'::text) OR (branch_id = ANY ((string_to_array(NULLIF(current_setting('app.current_branch_ids'::text, true), ''::text), ','::text))::uuid[])))));


--
-- Name: product_variants tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.product_variants USING (((tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::uuid) AND ((current_setting('app.current_scope'::text, true) = 'tenant'::text) OR (branch_id = ANY ((string_to_array(NULLIF(current_setting('app.current_branch_ids'::text, true), ''::text), ','::text))::uuid[]))))) WITH CHECK (((tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::uuid) AND ((current_setting('app.current_scope'::text, true) = 'tenant'::text) OR (branch_id = ANY ((string_to_array(NULLIF(current_setting('app.current_branch_ids'::text, true), ''::text), ','::text))::uuid[])))));


--
-- Name: products tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.products USING ((tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::uuid)) WITH CHECK ((tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::uuid));


--
-- Name: role_permissions tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.role_permissions USING ((EXISTS ( SELECT 1
   FROM public.roles
  WHERE ((roles.id = role_permissions.role_id) AND ((roles.tenant_id IS NULL) OR (roles.tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::uuid)))))) WITH CHECK ((EXISTS ( SELECT 1
   FROM public.roles
  WHERE ((roles.id = role_permissions.role_id) AND ((roles.tenant_id IS NULL) OR (roles.tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::uuid))))));


--
-- Name: roles tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.roles USING (((tenant_id IS NULL) OR (tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::uuid))) WITH CHECK (((tenant_id IS NULL) OR (tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::uuid)));


--
-- Name: social_posts tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.social_posts USING (((tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::uuid) AND ((current_setting('app.current_scope'::text, true) = 'tenant'::text) OR (branch_id = ANY ((string_to_array(NULLIF(current_setting('app.current_branch_ids'::text, true), ''::text), ','::text))::uuid[]))))) WITH CHECK (((tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::uuid) AND ((current_setting('app.current_scope'::text, true) = 'tenant'::text) OR (branch_id = ANY ((string_to_array(NULLIF(current_setting('app.current_branch_ids'::text, true), ''::text), ','::text))::uuid[])))));


--
-- Name: stock_reservations tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.stock_reservations USING (((tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::uuid) AND ((current_setting('app.current_scope'::text, true) = 'tenant'::text) OR (branch_id = ANY ((string_to_array(NULLIF(current_setting('app.current_branch_ids'::text, true), ''::text), ','::text))::uuid[]))))) WITH CHECK (((tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::uuid) AND ((current_setting('app.current_scope'::text, true) = 'tenant'::text) OR (branch_id = ANY ((string_to_array(NULLIF(current_setting('app.current_branch_ids'::text, true), ''::text), ','::text))::uuid[])))));


--
-- Name: try_on_consents tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.try_on_consents USING (((tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::uuid) AND ((current_setting('app.current_scope'::text, true) = 'tenant'::text) OR (branch_id = ANY ((string_to_array(NULLIF(current_setting('app.current_branch_ids'::text, true), ''::text), ','::text))::uuid[]))))) WITH CHECK (((tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::uuid) AND ((current_setting('app.current_scope'::text, true) = 'tenant'::text) OR (branch_id = ANY ((string_to_array(NULLIF(current_setting('app.current_branch_ids'::text, true), ''::text), ','::text))::uuid[])))));


--
-- Name: try_on_jobs tenant_isolation; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY tenant_isolation ON public.try_on_jobs USING (((tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::uuid) AND ((current_setting('app.current_scope'::text, true) = 'tenant'::text) OR (branch_id = ANY ((string_to_array(NULLIF(current_setting('app.current_branch_ids'::text, true), ''::text), ','::text))::uuid[]))))) WITH CHECK (((tenant_id = (NULLIF(current_setting('app.current_tenant_id'::text, true), ''::text))::uuid) AND ((current_setting('app.current_scope'::text, true) = 'tenant'::text) OR (branch_id = ANY ((string_to_array(NULLIF(current_setting('app.current_branch_ids'::text, true), ''::text), ','::text))::uuid[])))));


--
-- Name: try_on_consents; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.try_on_consents ENABLE ROW LEVEL SECURITY;

--
-- Name: try_on_jobs; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.try_on_jobs ENABLE ROW LEVEL SECURITY;

--
-- PostgreSQL database dump complete
--

SET search_path TO "$user", public;

INSERT INTO "schema_migrations" (version) VALUES
('20261225000056'),
('20261225000054'),
('20261225000053'),
('20261225000052'),
('20261225000048'),
('20261225000047'),
('20261225000046'),
('20261225000045'),
('20261225000044'),
('20261225000043'),
('20261225000042'),
('20261225000041'),
('20261225000040'),
('20261225000039'),
('20261225000038'),
('20261225000037'),
('20261225000036'),
('20261225000035'),
('20261225000034'),
('20261225000033'),
('20261225000031'),
('20261225000030'),
('20261225000029'),
('20261225000028'),
('20261225000027'),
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
('20261223000002');


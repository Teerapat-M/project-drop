import { act, fireEvent, render, screen, waitFor } from '@testing-library/react';
import { MemoryRouter } from 'react-router-dom';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { AuthProvider } from '../auth/AuthProvider';
import {
  CHAT_IMAGE_ERR_SIZE,
  CHAT_IMAGE_ERR_TYPE,
  CHAT_IMAGE_MAX_BYTES,
  resetChatImageUrlCache,
} from '../lib/chatImage';
import { bindChat, unbindChat } from '../lib/chatEvents';
import { mockMatchMedia } from '../test/matchMedia';
import { ChatLightbox } from './ChatSheet';
import { Layout } from './Layout';

const getSupabase = vi.hoisted(() =>
  vi.fn((): {
    storage: {
      from: (bucket: string) => {
        upload: ReturnType<typeof vi.fn>;
        createSignedUrl: ReturnType<typeof vi.fn>;
      };
    };
  } | null => null),
);
vi.mock('../supabase', () => ({
  getSupabase,
  isSupabaseConfigured: () => false,
}));

function jpegFile(name = 'pic.jpg'): File {
  const bytes = new Uint8Array([0xff, 0xd8, 0xff, 0xe0, 0, 1, 2, 3, 4, 5, 6, 7]);
  return new File([bytes], name, { type: 'image/jpeg' });
}

function changeFiles(input: HTMLElement, files: File[]) {
  Object.defineProperty(input, 'files', { configurable: true, value: files });
  fireEvent.change(input);
}

describe('chat bubble and sheet', () => {
  afterEach(() => {
    getSupabase.mockReturnValue(null);
    resetChatImageUrlCache();
  });

  it('shows a 44px bubble then the full-screen sheet', () => {
    mockMatchMedia(390);
    render(
      <AuthProvider>
        <MemoryRouter>
          <Layout />
        </MemoryRouter>
      </AuthProvider>,
    );
    act(() => {
      bindChat('demo-mint');
    });
    const bubble = screen.getByTestId('chat-bubble');
    expect(bubble).toHaveClass('tap-target');
    fireEvent.click(bubble);
    expect(screen.getByTestId('chat-sheet')).toBeInTheDocument();
    expect(screen.getByRole('dialog', { name: 'แชทกับเพื่อนร่วมทาง' })).toBeInTheDocument();
    expect(screen.getByTestId('chat-messages')).toHaveTextContent('น้องมิ้นท์');
    fireEvent.click(screen.getByText('ย่อ'));
    expect(screen.queryByTestId('chat-sheet')).toBeNull();
    expect(screen.getByTestId('chat-bubble')).toBeInTheDocument();
  });

  it('titles the sheet แชทกับเพื่อนร่วมทาง, not คนขับ', () => {
    mockMatchMedia(390);
    render(
      <AuthProvider>
        <MemoryRouter>
          <Layout />
        </MemoryRouter>
      </AuthProvider>,
    );
    act(() => {
      bindChat('demo-mint');
    });
    fireEvent.click(screen.getByTestId('chat-bubble'));
    expect(screen.getByText('แชทกับเพื่อนร่วมทาง')).toBeInTheDocument();
    expect(screen.queryByText('แชทกับคนขับ')).toBeNull();
    expect(screen.getByLabelText('ข้อความถึงเพื่อนร่วมทาง')).toBeInTheDocument();
  });

  it('prompts to open chat from a trip when none is bound', () => {
    mockMatchMedia(390);
    unbindChat();
    render(
      <AuthProvider>
        <MemoryRouter>
          <Layout />
        </MemoryRouter>
      </AuthProvider>,
    );
    fireEvent.click(screen.getByLabelText('แชทกับเพื่อนร่วมทาง'));
    expect(screen.getByTestId('chat-no-trip')).toHaveTextContent('เปิดแชทจากทริปที่คุณร่วม');
  });

  it('renders an image thumbnail and opens a full-size lightbox', () => {
    mockMatchMedia(390);
    render(
      <AuthProvider>
        <MemoryRouter>
          <Layout />
        </MemoryRouter>
      </AuthProvider>,
    );
    act(() => {
      bindChat('demo-mint');
    });
    fireEvent.click(screen.getByTestId('chat-bubble'));
    const thumb = screen.getByTestId('chat-msg-thumb');
    expect(thumb.querySelector('img')).toHaveAttribute('src', '/assets/speech_balloon_3d.png');
    fireEvent.click(thumb);
    expect(screen.getByTestId('chat-lightbox')).toBeInTheDocument();
    expect(screen.getByRole('dialog', { name: 'รูปเต็ม' })).toBeInTheDocument();
    fireEvent.click(screen.getByTestId('chat-lightbox'));
    expect(screen.queryByTestId('chat-lightbox')).toBeNull();
  });

  it('signs a fresh URL when the lightbox opens and retries onError once', async () => {
    resetChatImageUrlCache();
    const createSignedUrl = vi
      .fn()
      .mockResolvedValueOnce({
        data: { signedUrl: 'https://example.supabase.co/sign/open' },
        error: null,
      })
      .mockResolvedValueOnce({
        data: { signedUrl: 'https://example.supabase.co/sign/retry' },
        error: null,
      })
      .mockResolvedValue({
        data: { signedUrl: 'https://example.supabase.co/sign/third' },
        error: null,
      });
    getSupabase.mockReturnValue({
      storage: { from: () => ({ upload: vi.fn(), createSignedUrl }) },
    });
    const path =
      '11111111-1111-1111-1111-111111111111/aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee.jpg';
    render(<ChatLightbox path={path} demo={false} onClose={() => undefined} />);
    const img = await screen.findByTestId('chat-lightbox-img');
    expect(img).toHaveAttribute('src', 'https://example.supabase.co/sign/open');
    expect(createSignedUrl).toHaveBeenCalledTimes(1);
    fireEvent.error(img);
    await waitFor(() => {
      expect(screen.getByTestId('chat-lightbox-img')).toHaveAttribute(
        'src',
        'https://example.supabase.co/sign/retry',
      );
    });
    fireEvent.error(screen.getByTestId('chat-lightbox-img'));
    expect(createSignedUrl).toHaveBeenCalledTimes(2);
  });

  it('closes the lightbox on Escape', () => {
    mockMatchMedia(390);
    render(
      <AuthProvider>
        <MemoryRouter>
          <Layout />
        </MemoryRouter>
      </AuthProvider>,
    );
    act(() => {
      bindChat('demo-mint');
    });
    fireEvent.click(screen.getByTestId('chat-bubble'));
    fireEvent.click(screen.getByTestId('chat-msg-thumb'));
    expect(screen.getByTestId('chat-lightbox')).toBeInTheDocument();
    fireEvent.keyDown(window, { key: 'Escape' });
    expect(screen.queryByTestId('chat-lightbox')).toBeNull();
  });
});

describe('chat image attach', () => {
  const origToBlob = HTMLCanvasElement.prototype.toBlob;
  const origCreate = URL.createObjectURL;
  const origRevoke = URL.revokeObjectURL;

  afterEach(() => {
    vi.unstubAllGlobals();
    vi.restoreAllMocks();
    HTMLCanvasElement.prototype.toBlob = origToBlob;
    URL.createObjectURL = origCreate;
    URL.revokeObjectURL = origRevoke;
  });

  function mockCanvas() {
    vi.stubGlobal(
      'createImageBitmap',
      vi.fn(async () => ({ width: 2000, height: 1000, close: vi.fn() })),
    );
    vi.spyOn(HTMLCanvasElement.prototype, 'getContext').mockReturnValue({
      drawImage: vi.fn(),
    } as unknown as CanvasRenderingContext2D);
    HTMLCanvasElement.prototype.toBlob = (cb, type) => {
      cb(new Blob([new Uint8Array([0xff, 0xd8, 0xff])], { type: type || 'image/jpeg' }));
    };
  }

  function openSheet() {
    mockMatchMedia(390);
    render(
      <AuthProvider>
        <MemoryRouter>
          <Layout />
        </MemoryRouter>
      </AuthProvider>,
    );
    act(() => {
      bindChat('demo-mint');
    });
    fireEvent.click(screen.getByTestId('chat-bubble'));
  }

  it('previews a jpeg and lets the user remove it before send', async () => {
    URL.createObjectURL = vi.fn(() => 'blob:mock-preview');
    URL.revokeObjectURL = vi.fn();
    openSheet();
    changeFiles(screen.getByTestId('chat-attach-input'), [jpegFile()]);
    expect(await screen.findByTestId('chat-image-preview')).toBeInTheDocument();
    fireEvent.click(screen.getByLabelText('ลบรูป'));
    expect(screen.queryByTestId('chat-image-preview')).toBeNull();
  });

  it('shows Thai errors for the wrong type and a file over 5 MB', async () => {
    openSheet();
    const gif = new File([new Uint8Array([0x47, 0x49, 0x46, 0x38])], 'x.gif', {
      type: 'image/gif',
    });
    changeFiles(screen.getByTestId('chat-attach-input'), [gif]);
    expect(await screen.findByTestId('chat-send-error')).toHaveTextContent(CHAT_IMAGE_ERR_TYPE);

    const big = jpegFile('big.jpg');
    Object.defineProperty(big, 'size', { value: CHAT_IMAGE_MAX_BYTES + 1 });
    changeFiles(screen.getByTestId('chat-attach-input'), [big]);
    await waitFor(() => {
      expect(screen.getByTestId('chat-send-error')).toHaveTextContent(CHAT_IMAGE_ERR_SIZE);
    });
  });

  it('sends an image-only message and shows the thumbnail', async () => {
    URL.createObjectURL = vi.fn(() => 'blob:mock-preview');
    URL.revokeObjectURL = vi.fn();
    mockCanvas();
    openSheet();
    changeFiles(screen.getByTestId('chat-attach-input'), [jpegFile()]);
    await screen.findByTestId('chat-image-preview');
    fireEvent.click(screen.getByRole('button', { name: 'ส่ง' }));
    await waitFor(() => {
      expect(screen.queryByTestId('chat-image-preview')).toBeNull();
    });
    expect(screen.getAllByTestId('chat-msg-thumb').length).toBeGreaterThan(1);
  });
});

/*
 * Copyright (C) 2025 Jerome Blanchard <jayblanc@gmail.com>
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program.  If not, see <https://www.gnu.org/licenses/>.
 */
package fr.jayblanc.mbyte.store.files;

import fr.jayblanc.mbyte.store.files.exceptions.NodeNotEmptyException;
import fr.jayblanc.mbyte.store.files.exceptions.NodeNotFoundException;
import io.quarkus.narayana.jta.QuarkusTransaction;
import io.quarkus.test.junit.QuarkusTest;
import jakarta.inject.Inject;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

import java.io.ByteArrayInputStream;
import java.nio.charset.StandardCharsets;
import java.util.UUID;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

@QuarkusTest
public class FileServiceTest {

    @Inject FileService service;

    @BeforeEach
    public void bootstrapRootNode() {
        // The service creates its root node on first use, which requires an active transaction.
        QuarkusTransaction.requiringNew().run(() -> {
            try {
                service.get(FileService.ROOT_NODE_ID);
            } catch (NodeNotFoundException e) {
                throw new IllegalStateException(e);
            }
        });
    }

    @Test
    public void removeFolderWithSiblings() throws Exception {
        String folder = service.add(FileService.ROOT_NODE_ID, "folder-" + UUID.randomUUID());
        service.add(folder, "a");
        service.add(folder, "b");
        assertEquals(2, service.list(folder).size());

        service.remove(folder, "a");

        assertEquals(1, service.list(folder).size());
        assertEquals("b", service.list(folder).getFirst().getName());
        // read in a fresh transaction to avoid the persistence context cache of the test method
        assertEquals(1L, QuarkusTransaction.requiringNew().call(() -> service.get(folder).getSize()));
    }

    @Test
    public void removeEmptyFolder() throws Exception {
        String parent = service.add(FileService.ROOT_NODE_ID, "folder-" + UUID.randomUUID());
        service.add(parent, "empty");

        service.remove(parent, "empty");

        assertTrue(service.list(parent).isEmpty());
    }

    @Test
    public void removeNonEmptyFolderIsRefused() throws Exception {
        String parent = service.add(FileService.ROOT_NODE_ID, "folder-" + UUID.randomUUID());
        String child = service.add(parent, "full");
        service.add(child, "c.txt", new ByteArrayInputStream("content c".getBytes(StandardCharsets.UTF_8)));

        assertThrows(NodeNotEmptyException.class, () -> service.remove(parent, "full"));
        assertEquals(1, service.list(parent).size());
    }

    @Test
    public void removeUnknownNodeIsNotFound() throws Exception {
        String parent = service.add(FileService.ROOT_NODE_ID, "folder-" + UUID.randomUUID());

        assertThrows(NodeNotFoundException.class, () -> service.remove(parent, "missing"));
    }
}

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
package fr.jayblanc.mbyte.manager.core.docker.task;

import com.github.dockerjava.api.DockerClient;
import fr.jayblanc.mbyte.manager.core.runtime.task.store.CreateDockerStoreTask;
import fr.jayblanc.mbyte.manager.process.TaskException;
import fr.jayblanc.mbyte.manager.process.TaskStatus;
import fr.jayblanc.mbyte.manager.process.entity.ProcessContext;
import io.quarkus.test.junit.QuarkusTest;
import jakarta.inject.Inject;
import jakarta.transaction.Transactional;
import org.junit.jupiter.api.AfterAll;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.TestInstance;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

/**
 * Restarting a stopped store runs the creation task again on an existing container:
 * the task must recognize the container it created itself.
 * The container is only created, never started, so any local image is enough.
 */
@QuarkusTest
@TestInstance(TestInstance.Lifecycle.PER_CLASS)
public class CreateDockerStoreTaskIdempotenceTest {

    private static final String IMAGE = "postgres:latest";

    private String networkName;
    private String volumeName;
    private String containerName;

    @Inject CreateDockerStoreTask task;
    @Inject DockerClient client;

    @BeforeAll
    public void setup() {
        String suffix = Long.toString(System.currentTimeMillis());
        networkName = "test_create_store_idem_network_" + suffix;
        volumeName = "test_create_store_idem_volume_" + suffix;
        containerName = "test_create_store_idem_container_" + suffix;
        client.createNetworkCmd().withName(networkName).exec();
        client.createVolumeCmd().withName(volumeName).exec();
    }

    @AfterAll
    public void cleanup() {
        try {
            client.removeContainerCmd(containerName).withForce(true).exec();
        } catch (RuntimeException ignored) {
            // container was not created
        }
        client.removeNetworkCmd(networkName).exec();
        client.removeVolumeCmd(volumeName).exec();
    }

    @Test
    @Transactional
    public void testCreateStoreTwice() throws TaskException {
        task.setContext(buildContext());
        task.execute();
        assertEquals(TaskStatus.COMPLETED, task.getStatus());
        assertTrue(task.getLog().contains("Store container created"), task.getLog());

        task.setContext(buildContext());
        task.execute();
        assertEquals(TaskStatus.COMPLETED, task.getStatus());
        assertTrue(task.getLog().contains("Store container already exists"), task.getLog());
    }

    private ProcessContext buildContext() {
        ProcessContext context = new ProcessContext();
        context.setValue(CreateDockerStoreTask.NETWORK_NAME, networkName);
        context.setValue(CreateDockerStoreTask.STORE_IMAGE_NAME, IMAGE);
        context.setValue(CreateDockerStoreTask.STORE_NAME, "mystore");
        context.setValue(CreateDockerStoreTask.STORE_VOLUME_NAME, volumeName);
        context.setValue(CreateDockerStoreTask.STORE_CONTAINER_NAME, containerName);
        context.setValue(CreateDockerStoreTask.STORE_OWNER, "sheldon");
        context.setValue(CreateDockerStoreTask.STORE_FQDN, "mystore.stores.local.test");
        context.setValue(CreateDockerStoreTask.STORE_TOPOLOGY_ENABLED, false);
        context.setValue(CreateDockerStoreTask.STORE_DB_CONTAINER_NAME, "mystore.db");
        context.setValue(CreateDockerStoreTask.STORE_DB_NAME, "test");
        context.setValue(CreateDockerStoreTask.STORE_DB_USER, "test");
        context.setValue(CreateDockerStoreTask.STORE_DB_PASSWORD, "test");
        return context;
    }
}
